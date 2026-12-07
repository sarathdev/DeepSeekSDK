import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DeepSeekSDK

private func chunkLine(
    content: String? = nil,
    reasoning: String? = nil,
    finishReason: String? = nil,
    usage: Bool = false
) -> String {
    func quoted(_ value: String?) -> String {
        value.map { "\"\($0)\"" } ?? "null"
    }
    let usageJSON = usage
        ? #","usage":{"prompt_tokens":5,"completion_tokens":7,"total_tokens":12,"completion_tokens_details":{"reasoning_tokens":4}}"#
        : ""
    return #"data: {"id":"s1","object":"chat.completion.chunk","created":1700000000,"model":"deepseek-flash","choices":[{"index":0,"delta":{"role":"assistant","content":"#
        + quoted(content)
        + #","reasoning_content":"#
        + quoted(reasoning)
        + #"},"finish_reason":"#
        + quoted(finishReason)
        + "}]"
        + usageJSON
        + "}"
}

private let helloStream = [
    chunkLine(content: "Hel"),
    chunkLine(content: "lo"),
    chunkLine(content: "", finishReason: "stop", usage: true),
    "data: [DONE]",
].joined(separator: "\n\n")

private func collect(
    _ stream: AsyncThrowingStream<ChatCompletionChunk, Error>
) async throws -> [ChatCompletionChunk] {
    var chunks: [ChatCompletionChunk] = []
    for try await chunk in stream {
        chunks.append(chunk)
    }
    return chunks
}

/// Drains a stream that is expected to fail, returning what arrived first.
private func drain(
    _ stream: AsyncThrowingStream<ChatCompletionChunk, Error>
) async -> (chunks: [ChatCompletionChunk], error: (any Error)?) {
    var chunks: [ChatCompletionChunk] = []
    do {
        for try await chunk in stream {
            chunks.append(chunk)
        }
        return (chunks, nil)
    } catch {
        return (chunks, error)
    }
}

@Suite struct SSEParserTests {
    @Test func classifiesLines() {
        #expect(SSEParser.parse(#"data: {"a":1}"#) == .data(#"{"a":1}"#))
        #expect(SSEParser.parse(#"data:{"a":1}"#) == .data(#"{"a":1}"#))
        #expect(SSEParser.parse("data: {\"a\":1}\r") == .data(#"{"a":1}"#))
        #expect(SSEParser.parse("data: [DONE]") == .done)
        #expect(SSEParser.parse("data:[DONE]") == .done)
        #expect(SSEParser.parse(": keep-alive") == .ignored)
        #expect(SSEParser.parse("") == .ignored)
        #expect(SSEParser.parse("data:") == .ignored)
        #expect(SSEParser.parse("event: message") == .ignored)
        #expect(SSEParser.parse("id: 7") == .ignored)
    }
}

@Suite struct StreamingRequestTests {
    @Test func setsStreamFlagAndEventStreamAcceptHeader() async throws {
        let (client, transport) = makeClient(status: 200, body: helloStream)
        let request = ChatCompletionRequest(model: .v4Pro, messages: [.user("Hi")], maxTokens: 64)
        _ = try await collect(client.chatStream(request))

        #expect(transport.requests.count == 1)
        let recorded = try #require(transport.requests.first)
        #expect(recorded.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(recorded.httpMethod == "POST")
        #expect(recorded.value(forHTTPHeaderField: "Accept") == "text/event-stream")
        #expect(recorded.value(forHTTPHeaderField: "Authorization") == "Bearer \(testKey)")

        let json = try jsonBody(of: recorded)
        #expect(Set(json.keys) == ["model", "messages", "max_tokens", "stream"])
        #expect(json["stream"] as? Bool == true)
        #expect(json["model"] as? String == "deepseek-v4-pro")
        #expect(json["max_tokens"] as? Int == 64)
    }

    @Test func nonStreamingRequestsDoNotSetTheStreamFlag() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        _ = try await client.chat(messages: [.user("Hi")])

        let json = try jsonBody(of: transport.requests.first)
        #expect(json["stream"] == nil)
    }

    @Test func emptyAPIKeyFailsWithoutSendingARequest() async {
        let (client, transport) = makeClient(configuration: DeepSeekConfiguration(apiKey: "")) { _ in
            httpResponse(status: 200, body: helloStream)
        }
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        guard case .missingAPIKey? = result.error as? DeepSeekError else {
            Issue.record("Expected missingAPIKey, got \(String(describing: result.error))")
            return
        }
        #expect(transport.requests.isEmpty)
    }
}

@Suite struct StreamingResponseTests {
    @Test func yieldsChunksInOrderAndFinishesAtDone() async throws {
        let (client, _) = makeClient(status: 200, body: helloStream)
        let chunks = try await collect(client.chatStream(messages: [.user("Hi")]))

        #expect(chunks.count == 3)
        #expect(chunks.compactMap { $0.choices.first?.delta.content }.joined() == "Hello")
        #expect(chunks.allSatisfy { $0.id == "s1" && $0.model == "deepseek-flash" })
        #expect(chunks.first?.choices.first?.finishReason == nil)
        #expect(chunks.last?.choices.first?.finishReason == .stop)
    }

    @Test func lastChunkCarriesUsage() async throws {
        let (client, _) = makeClient(status: 200, body: helloStream)
        let chunks = try await collect(client.chatStream(messages: [.user("Hi")]))

        #expect(chunks.dropLast().allSatisfy { $0.usage == nil })
        let usage = try #require(chunks.last?.usage)
        #expect(usage.totalTokens == 12)
        #expect(usage.completionTokensDetails?.reasoningTokens == 4)
    }

    @Test func deliversReasoningBeforeContent() async throws {
        let body = [
            chunkLine(reasoning: "Let me "),
            chunkLine(reasoning: "think."),
            chunkLine(content: "42"),
            chunkLine(content: "", finishReason: "stop"),
            "data: [DONE]",
        ].joined(separator: "\n")
        let (client, _) = makeClient(status: 200, body: body)
        let chunks = try await collect(client.chatStream(messages: [.user("Hi")]))

        #expect(chunks.compactMap { $0.choices.first?.delta.reasoningContent }.joined() == "Let me think.")
        #expect(chunks.compactMap { $0.choices.first?.delta.content }.joined() == "42")
        #expect(chunks.first?.choices.first?.delta.content == nil)
    }

    @Test func skipsKeepAliveCommentsAndUnknownFields() async throws {
        let body = [
            ": keep-alive",
            ": keep-alive",
            "event: message",
            chunkLine(content: "Hi"),
            ": keep-alive",
            chunkLine(content: "", finishReason: "stop"),
            "data: [DONE]",
        ].joined(separator: "\n")
        let (client, _) = makeClient(status: 200, body: body)
        let chunks = try await collect(client.chatStream(messages: [.user("Hi")]))

        #expect(chunks.count == 2)
    }

    @Test func ignoresAnythingAfterDone() async throws {
        let body = [chunkLine(content: "A"), "data: [DONE]", chunkLine(content: "B"), "data: not json"]
            .joined(separator: "\n")
        let (client, _) = makeClient(status: 200, body: body)
        let chunks = try await collect(client.chatStream(messages: [.user("Hi")]))

        #expect(chunks.count == 1)
    }

    @Test func finishesNormallyWhenTheStreamEndsWithoutDone() async throws {
        let body = [chunkLine(content: "A"), chunkLine(content: "B")].joined(separator: "\n")
        let (client, _) = makeClient(status: 200, body: body)
        let chunks = try await collect(client.chatStream(messages: [.user("Hi")]))

        #expect(chunks.count == 2)
    }
}

@Suite struct StreamingFailureTests {
    @Test func httpErrorStatusThrowsMappedErrorWithMessage() async {
        let (client, _) = makeClient(status: 429, body: #"{"error":{"message":"Slow down"}}"#)
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        #expect(result.chunks.isEmpty)
        guard case .rateLimited(let message)? = result.error as? DeepSeekError else {
            Issue.record("Expected rateLimited, got \(String(describing: result.error))")
            return
        }
        #expect(message == "Slow down")
    }

    @Test func multiLineErrorBodyIsParsed() async {
        let body = "{\n  \"error\": {\n    \"message\": \"Authentication Fails\"\n  }\n}"
        let (client, _) = makeClient(status: 401, body: body)
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        guard case .invalidAPIKey(let message)? = result.error as? DeepSeekError else {
            Issue.record("Expected invalidAPIKey, got \(String(describing: result.error))")
            return
        }
        #expect(message == "Authentication Fails")
    }

    @Test func malformedChunkThrowsInvalidResponseAfterEarlierChunks() async {
        let body = [chunkLine(content: "A"), "data: {not json}", chunkLine(content: "B")]
            .joined(separator: "\n")
        let (client, _) = makeClient(status: 200, body: body)
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        #expect(result.chunks.count == 1)
        guard case .invalidResponse? = result.error as? DeepSeekError else {
            Issue.record("Expected invalidResponse, got \(String(describing: result.error))")
            return
        }
    }

    @Test func connectionFailureBeforeTheResponseMapsToNetworkError() async {
        let (client, _) = makeClient { _ in throw URLError(.notConnectedToInternet) }
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        #expect(result.chunks.isEmpty)
        guard case .networkError(let underlying)? = result.error as? DeepSeekError else {
            Issue.record("Expected networkError, got \(String(describing: result.error))")
            return
        }
        #expect((underlying as? URLError)?.code == .notConnectedToInternet)
    }

    @Test func connectionDroppedMidStreamKeepsEarlierChunksThenThrows() async {
        let body = [chunkLine(content: "A"), chunkLine(content: "B")].joined(separator: "\n")
        let (client, _) = makeClient(streamFailure: URLError(.networkConnectionLost)) { _ in
            httpResponse(status: 200, body: body)
        }
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        #expect(result.chunks.count == 2)
        guard case .networkError(let underlying)? = result.error as? DeepSeekError else {
            Issue.record("Expected networkError, got \(String(describing: result.error))")
            return
        }
        #expect((underlying as? URLError)?.code == .networkConnectionLost)
    }

    @Test func cancelledTransportThrowsCancellationError() async {
        let (client, _) = makeClient { _ in throw URLError(.cancelled) }
        let result = await drain(client.chatStream(messages: [.user("Hi")]))

        #expect(result.error is CancellationError)
    }
}
