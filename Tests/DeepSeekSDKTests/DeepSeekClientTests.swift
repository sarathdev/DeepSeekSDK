import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DeepSeekSDK

@Suite struct RequestTests {
    @Test func usesDocumentedEndpointAndHeaders() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        _ = try await client.sendPrompt("Hi")

        #expect(transport.requests.count == 1)
        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(testKey)")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func serializesModelAndSingleUserMessage() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        _ = try await client.sendPrompt("Emoji 😀 and \"quotes\"")

        let body = try #require(transport.requests.first?.httpBody)
        let object = try JSONSerialization.jsonObject(with: body)
        let json = try #require(object as? [String: Any])
        #expect(Set(json.keys) == ["model", "messages"])
        #expect(json["model"] as? String == "deepseek-flash")

        let messages = try #require(json["messages"] as? [[String: Any]])
        #expect(messages.count == 1)
        #expect(messages.first?["role"] as? String == "user")
        #expect(messages.first?["content"] as? String == "Emoji 😀 and \"quotes\"")
    }

    @Test func emptyAPIKeyFailsWithoutSendingARequest() async {
        let (client, transport) = makeClient(configuration: DeepSeekConfiguration(apiKey: "  ")) { _ in
            httpResponse(status: 200, body: successBody)
        }
        let error = await failure(of: client)

        guard case .missingAPIKey? = error as? DeepSeekError else {
            Issue.record("Expected missingAPIKey, got \(String(describing: error))")
            return
        }
        #expect(transport.requests.isEmpty)
    }
}

@Suite struct ResponseTests {
    @Test func returnsContentOfFirstChoice() async throws {
        let (client, _) = makeClient(status: 200, body: successBody)
        let reply = try await client.sendPrompt("Hi")
        #expect(reply == "Paris")
    }

    @Test func toleratesKeepAliveBlankLinesBeforeTheBody() async throws {
        let (client, _) = makeClient(status: 200, body: "\n\n\n" + successBody)
        let reply = try await client.sendPrompt("Hi")
        #expect(reply == "Paris")
    }

    @Test func nullContentReportsFinishReason() async {
        let body = #"{"id":"a","model":"deepseek-flash","created":1,"choices":[{"index":0,"finish_reason":"length","message":{"content":null}}]}"#
        let (client, _) = makeClient(status: 200, body: body)
        let error = await failure(of: client)

        guard case .emptyContent(let finishReason)? = error as? DeepSeekError else {
            Issue.record("Expected emptyContent, got \(String(describing: error))")
            return
        }
        #expect(finishReason == "length")
    }

    @Test(arguments: ["[1,2,3]", "not json", "", #"{"choices":[]}"#, #"{"unexpected":true}"#])
    func malformedSuccessBodyThrowsInsteadOfHanging(body: String) async {
        let (client, _) = makeClient(status: 200, body: body)
        let error = await failure(of: client)

        guard case .invalidResponse? = error as? DeepSeekError else {
            Issue.record("Expected invalidResponse, got \(String(describing: error))")
            return
        }
    }
}

@Suite struct HTTPStatusTests {
    private static let errorBody = #"{"error":{"message":"Something went wrong","type":"x"}}"#

    @Test func status401MapsToInvalidAPIKey() async {
        let (client, _) = makeClient(status: 401, body: Self.errorBody)
        let error = await failure(of: client)

        guard case .invalidAPIKey(let message)? = error as? DeepSeekError else {
            Issue.record("Expected invalidAPIKey, got \(String(describing: error))")
            return
        }
        #expect(message == "Something went wrong")
    }

    @Test func status402MapsToInsufficientBalance() async {
        let (client, _) = makeClient(status: 402, body: Self.errorBody)
        let error = await failure(of: client)
        guard case .insufficientBalance? = error as? DeepSeekError else {
            Issue.record("Expected insufficientBalance")
            return
        }
    }

    @Test(arguments: [400, 422])
    func invalidRequestStatuses(status: Int) async {
        let (client, _) = makeClient(status: status, body: Self.errorBody)
        let error = await failure(of: client)

        guard case .invalidRequest(let code, let message)? = error as? DeepSeekError else {
            Issue.record("Expected invalidRequest, got \(String(describing: error))")
            return
        }
        #expect(code == status)
        #expect(message == "Something went wrong")
    }

    @Test func status429MapsToRateLimited() async {
        let (client, _) = makeClient(status: 429, body: Self.errorBody)
        let error = await failure(of: client)
        guard case .rateLimited? = error as? DeepSeekError else {
            Issue.record("Expected rateLimited")
            return
        }
    }

    @Test(arguments: [500, 503, 504])
    func serverErrorStatuses(status: Int) async {
        let (client, _) = makeClient(status: status, body: Self.errorBody)
        let error = await failure(of: client)

        guard case .serverError(let code, _)? = error as? DeepSeekError else {
            Issue.record("Expected serverError, got \(String(describing: error))")
            return
        }
        #expect(code == status)
    }

    @Test func otherStatusesMapToUnexpectedStatus() async {
        let (client, _) = makeClient(status: 404, body: "")
        let error = await failure(of: client)

        guard case .unexpectedStatus(let code, let message)? = error as? DeepSeekError else {
            Issue.record("Expected unexpectedStatus, got \(String(describing: error))")
            return
        }
        #expect(code == 404)
        #expect(message == nil)
    }

    @Test func nonJSONErrorBodyIsKeptAsTheMessage() async {
        let (client, _) = makeClient(status: 503, body: "Service Unavailable\n")
        let error = await failure(of: client)

        guard case .serverError(_, let message)? = error as? DeepSeekError else {
            Issue.record("Expected serverError, got \(String(describing: error))")
            return
        }
        #expect(message == "Service Unavailable")
    }

    @Test func errorsNeverContainTheAPIKey() async throws {
        let (client, _) = makeClient(status: 401, body: Self.errorBody)
        let thrown = await failure(of: client)
        let error = try #require(thrown)

        #expect(!String(describing: error).contains(testKey))
        #expect(!error.localizedDescription.contains(testKey))
    }
}

@Suite struct NetworkFailureTests {
    @Test(arguments: [
        URLError.Code.notConnectedToInternet.rawValue,
        URLError.Code.timedOut.rawValue,
        URLError.Code.networkConnectionLost.rawValue,
    ])
    func urlErrorsMapToNetworkError(rawCode: Int) async {
        let code = URLError.Code(rawValue: rawCode)
        let (client, _) = makeClient { _ in throw URLError(URLError.Code(rawValue: rawCode)) }
        let error = await failure(of: client)

        guard case .networkError(let underlying)? = error as? DeepSeekError else {
            Issue.record("Expected networkError, got \(String(describing: error))")
            return
        }
        #expect((underlying as? URLError)?.code == code)
    }

    @Test func cancelledRequestThrowsCancellationError() async {
        let (client, _) = makeClient { _ in throw URLError(.cancelled) }
        let error = await failure(of: client)
        #expect(error is CancellationError)
    }
}

@Suite struct CompletionHandlerTests {
    @Test func deliversSuccess() async throws {
        let (client, _) = makeClient(status: 200, body: successBody)
        let result: Result<String, Error> = await withCheckedContinuation { continuation in
            _ = client.sendPrompt("Hi") { continuation.resume(returning: $0) }
        }
        let reply = try result.get()
        #expect(reply == "Paris")
    }

    @Test func deliversFailure() async {
        let (client, _) = makeClient(status: 429, body: "")
        let result: Result<String, Error> = await withCheckedContinuation { continuation in
            _ = client.sendPrompt("Hi") { continuation.resume(returning: $0) }
        }

        guard case .failure(let error) = result, case .rateLimited? = error as? DeepSeekError else {
            Issue.record("Expected rateLimited failure, got \(result)")
            return
        }
    }
}
