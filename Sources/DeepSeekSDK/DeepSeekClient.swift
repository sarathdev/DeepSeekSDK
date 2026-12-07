import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A client for the DeepSeek chat completions API.
///
/// ```swift
/// let client = DeepSeekClient(apiKey: apiKey)
/// let completion = try await client.chat(messages: [
///     .system("You are a helpful assistant."),
///     .user("What is the capital of France?"),
/// ])
/// print(completion.choices.first?.message.content ?? "")
/// ```
public final class DeepSeekClient: Sendable {
    private let configuration: DeepSeekConfiguration
    private let transport: any HTTPTransport

    /// Creates a client that talks to `https://api.deepseek.com`.
    ///
    /// - Parameter apiKey: Your DeepSeek API key. It is only ever sent in the
    ///   `Authorization` header and is never logged.
    public convenience init(apiKey: String) {
        self.init(configuration: DeepSeekConfiguration(apiKey: apiKey))
    }

    /// Creates a client with custom connection settings.
    ///
    /// - Parameters:
    ///   - configuration: The API key, base URL and timeout to use.
    ///   - session: The session that performs requests. Pass your own to
    ///     control caching, proxies or protocol classes.
    public convenience init(configuration: DeepSeekConfiguration, session: URLSession = .shared) {
        self.init(configuration: configuration, transport: URLSessionTransport(session: session))
    }

    init(configuration: DeepSeekConfiguration, transport: any HTTPTransport) {
        self.configuration = configuration
        self.transport = transport
    }

    // MARK: - Chat completions

    /// Creates a chat completion.
    ///
    /// Cancelling the calling task cancels the request.
    ///
    /// - Throws: ``DeepSeekError`` for configuration, HTTP, network and
    ///   decoding failures, or `CancellationError` if the task was cancelled.
    public func chat(_ request: ChatCompletionRequest) async throws -> ChatCompletion {
        let urlRequest = try makeURLRequest(path: "chat/completions", body: request)
        let (data, response) = try await perform(urlRequest)

        guard (200..<300).contains(response.statusCode) else {
            throw DeepSeekClient.apiError(statusCode: response.statusCode, body: data)
        }

        do {
            return try JSONDecoder().decode(ChatCompletion.self, from: data)
        } catch {
            throw DeepSeekError.invalidResponse(String(describing: error))
        }
    }

    /// Creates a chat completion from a conversation, using the API's
    /// default generation settings.
    ///
    /// To continue a conversation, append the reply as an
    /// ``ChatMessage/assistant(_:)`` message followed by the next user message.
    public func chat(
        messages: [ChatMessage],
        model: DeepSeekModel = .flash
    ) async throws -> ChatCompletion {
        try await chat(ChatCompletionRequest(model: model, messages: messages))
    }

    // MARK: - Streaming

    /// Creates a chat completion and delivers it incrementally.
    ///
    /// ```swift
    /// for try await chunk in client.chatStream(messages: [.user("Hello")]) {
    ///     print(chunk.choices.first?.delta.content ?? "", terminator: "")
    /// }
    /// ```
    ///
    /// The request starts when the stream is created. Breaking out of the
    /// loop, or cancelling the task that iterates it, cancels the request.
    /// The stream throws the errors described in ``chat(_:)``.
    public func chatStream(_ request: ChatCompletionRequest) -> AsyncThrowingStream<ChatCompletionChunk, Error> {
        AsyncThrowingStream<ChatCompletionChunk, Error> { continuation in
            let task = Task {
                do {
                    let urlRequest = try self.makeURLRequest(
                        path: "chat/completions",
                        body: StreamingChatBody(request: request),
                        accept: "text/event-stream"
                    )
                    let decoder = JSONDecoder()
                    var statusCode: Int?
                    var errorBody: [String] = []

                    events: for try await event in self.transport.stream(urlRequest) {
                        switch event {
                        case .response(let response):
                            statusCode = response.statusCode
                        case .line(let line):
                            guard let statusCode, (200..<300).contains(statusCode) else {
                                errorBody.append(line)
                                continue events
                            }
                            switch SSEParser.parse(line) {
                            case .ignored:
                                continue events
                            case .done:
                                break events
                            case .data(let payload):
                                do {
                                    let chunk = try decoder.decode(ChatCompletionChunk.self, from: Data(payload.utf8))
                                    continuation.yield(chunk)
                                } catch {
                                    throw DeepSeekError.invalidResponse(String(describing: error))
                                }
                            }
                        }
                    }

                    guard let finalStatus = statusCode else {
                        // The transport ended without a response, which
                        // happens when the request was cancelled.
                        throw CancellationError()
                    }
                    guard (200..<300).contains(finalStatus) else {
                        let body = Data(errorBody.joined(separator: "\n").utf8)
                        throw DeepSeekClient.apiError(statusCode: finalStatus, body: body)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: DeepSeekClient.mapTransportError(error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Streams a chat completion for a conversation, using the API's
    /// default generation settings.
    public func chatStream(
        messages: [ChatMessage],
        model: DeepSeekModel = .flash
    ) -> AsyncThrowingStream<ChatCompletionChunk, Error> {
        chatStream(ChatCompletionRequest(model: model, messages: messages))
    }

    // MARK: - Single prompt

    /// Sends a single user message and returns the model's reply.
    ///
    /// - Parameter prompt: The user's message.
    /// - Returns: The text of the first choice.
    /// - Throws: The errors described in ``chat(_:)``, plus
    ///   ``DeepSeekError/emptyContent(finishReason:)`` when the model
    ///   returned no reply text.
    public func sendPrompt(_ prompt: String) async throws -> String {
        let completion = try await chat(messages: [.user(prompt)])

        guard let choice = completion.choices.first else {
            throw DeepSeekError.invalidResponse("The response contained no choices.")
        }
        guard let content = choice.message.content, !content.isEmpty else {
            throw DeepSeekError.emptyContent(finishReason: choice.finishReason?.rawValue)
        }
        return content
    }

    /// Sends a single user message and delivers the reply to a completion handler.
    ///
    /// The handler is called exactly once, on an arbitrary background executor.
    ///
    /// - Parameters:
    ///   - prompt: The user's message.
    ///   - completion: Receives the reply text, or the error described in
    ///     ``sendPrompt(_:)``.
    /// - Returns: The task running the request. Cancel it to cancel the request.
    @discardableResult
    public func sendPrompt(
        _ prompt: String,
        completion: @escaping @Sendable (Result<String, Error>) -> Void
    ) -> Task<Void, Never> {
        Task {
            do {
                let content = try await self.sendPrompt(prompt)
                completion(.success(content))
            } catch {
                completion(.failure(error))
            }
        }
    }

    // MARK: - Request construction

    private func makeURLRequest<Body: Encodable>(
        path: String,
        body: Body,
        accept: String = "application/json"
    ) throws -> URLRequest {
        let apiKey = configuration.apiKey
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DeepSeekError.missingAPIKey
        }

        var request = URLRequest(url: configuration.baseURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.timeoutInterval = configuration.timeout
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    // MARK: - Transport and error mapping

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            return try await transport.send(request)
        } catch {
            throw DeepSeekClient.mapTransportError(error)
        }
    }

    static func mapTransportError(_ error: any Error) -> any Error {
        if error is CancellationError || error is DeepSeekError {
            return error
        }
        if let urlError = error as? URLError, urlError.code == .cancelled {
            return CancellationError()
        }
        return DeepSeekError.networkError(error)
    }

    static func apiError(statusCode: Int, body: Data) -> DeepSeekError {
        let message = errorMessage(from: body)
        switch statusCode {
        case 401:
            return .invalidAPIKey(message: message)
        case 402:
            return .insufficientBalance(message: message)
        case 400, 422:
            return .invalidRequest(statusCode: statusCode, message: message)
        case 429:
            return .rateLimited(message: message)
        case 500...599:
            return .serverError(statusCode: statusCode, message: message)
        default:
            return .unexpectedStatus(statusCode: statusCode, message: message)
        }
    }

    /// Extracts a human-readable message from an error response body.
    ///
    /// The documented error pages do not specify the body's shape, so this
    /// tries the OpenAI-style envelope and falls back to the raw text.
    static func errorMessage(from body: Data) -> String? {
        if let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: body),
           let message = envelope.error.message, !message.isEmpty {
            return message
        }
        let text = String(decoding: body, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : String(text.prefix(500))
    }
}
