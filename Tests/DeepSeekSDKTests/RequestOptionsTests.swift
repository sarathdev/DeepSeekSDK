import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DeepSeekSDK

/// Sends a request through a mock client and returns the JSON it produced.
private func sentJSON(for request: ChatCompletionRequest) async throws -> [String: Any] {
    let (client, transport) = makeClient(status: 200, body: successBody)
    _ = try await client.chat(request)
    return try jsonBody(of: transport.requests.first)
}

@Suite struct ThinkingOptionTests {
    @Test func omitsThinkingFieldsByDefault() async throws {
        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.user("Hi")]))

        #expect(json["thinking"] == nil)
        #expect(json["reasoning_effort"] == nil)
        #expect(json["response_format"] == nil)
    }

    @Test func serializesThinkingDisabledAsTypedObject() async throws {
        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.user("Hi")], thinking: .disabled))

        #expect(json["thinking"] as? [String: String] == ["type": "disabled"])
        #expect(json["reasoning_effort"] == nil)
    }

    @Test func serializesThinkingEnabled() async throws {
        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.user("Hi")], thinking: .enabled))

        #expect(json["thinking"] as? [String: String] == ["type": "enabled"])
    }

    @Test(arguments: [
        (ReasoningEffort.off, "none"),
        (ReasoningEffort.low, "low"),
        (ReasoningEffort.high, "high"),
        (ReasoningEffort.max, "max"),
        (ReasoningEffort(rawValue: "future-level"), "future-level"),
    ])
    func serializesReasoningEffort(effort: ReasoningEffort, expected: String) async throws {
        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.user("Hi")], reasoningEffort: effort))

        #expect(json["reasoning_effort"] as? String == expected)
        #expect(json["thinking"] == nil)
    }

    @Test func sendsBothWhenBothAreSet() async throws {
        let request = ChatCompletionRequest(
            model: .v4Pro,
            messages: [.user("Hi")],
            thinking: .enabled,
            reasoningEffort: .max
        )
        let json = try await sentJSON(for: request)

        #expect(json["thinking"] as? [String: String] == ["type": "enabled"])
        #expect(json["reasoning_effort"] as? String == "max")
    }
}

@Suite struct ResponseFormatTests {
    @Test func serializesJSONObjectFormat() async throws {
        let request = ChatCompletionRequest(messages: [.user("Reply in JSON.")], responseFormat: .jsonObject)
        let json = try await sentJSON(for: request)

        #expect(json["response_format"] as? [String: String] == ["type": "json_object"])
    }

    @Test func serializesTextFormat() async throws {
        let request = ChatCompletionRequest(messages: [.user("Hi")], responseFormat: .text)
        let json = try await sentJSON(for: request)

        #expect(json["response_format"] as? [String: String] == ["type": "text"])
    }
}

@Suite struct RequestOptionsStreamingTests {
    @Test func streamingRequestsCarryTheSameOptions() async throws {
        let body = "data: [DONE]"
        let (client, transport) = makeClient(status: 200, body: body)
        let request = ChatCompletionRequest(
            messages: [.user("Hi")],
            thinking: .disabled,
            responseFormat: .jsonObject
        )
        for try await _ in client.chatStream(request) {}

        let json = try jsonBody(of: transport.requests.first)
        #expect(json["stream"] as? Bool == true)
        #expect(json["thinking"] as? [String: String] == ["type": "disabled"])
        #expect(json["response_format"] as? [String: String] == ["type": "json_object"])
    }
}

@Suite struct RequestCodableTests {
    @Test func requestRoundTripsThroughJSON() throws {
        let request = ChatCompletionRequest(
            model: .v4Pro,
            messages: [.system("Be brief."), .user("Hi")],
            maxTokens: 100,
            temperature: 0.2,
            topP: 0.95,
            stop: ["END"],
            thinking: .disabled,
            reasoningEffort: .low,
            responseFormat: .jsonObject
        )
        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(ChatCompletionRequest.self, from: data)

        #expect(decoded == request)
    }
}
