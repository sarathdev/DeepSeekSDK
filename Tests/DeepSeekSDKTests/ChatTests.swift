import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DeepSeekSDK

@Suite struct ChatRequestTests {
    @Test func serializesMultiTurnConversationInOrder() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        _ = try await client.chat(messages: [
            .system("Be brief."),
            .user("Capital of France?"),
            .assistant("Paris"),
            .user("And Italy?"),
        ])

        let json = try jsonBody(of: transport.requests.first)
        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages.map { $0["role"] } == ["system", "user", "assistant", "user"])
        #expect(messages.map { $0["content"] } == ["Be brief.", "Capital of France?", "Paris", "And Italy?"])
        #expect(messages.allSatisfy { Set($0.keys) == ["role", "content"] })
    }

    @Test func defaultsToFlashAndOmitsUnsetParameters() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        _ = try await client.chat(messages: [.user("Hi")])

        let json = try jsonBody(of: transport.requests.first)
        #expect(Set(json.keys) == ["model", "messages"])
        #expect(json["model"] as? String == "deepseek-flash")
    }

    @Test func serializesModelAndGenerationParameters() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        let request = ChatCompletionRequest(
            model: .v4Pro,
            messages: [.user("Hi")],
            maxTokens: 256,
            temperature: 0.5,
            topP: 0.9,
            stop: ["END"]
        )
        _ = try await client.chat(request)

        let json = try jsonBody(of: transport.requests.first)
        #expect(Set(json.keys) == ["model", "messages", "max_tokens", "temperature", "top_p", "stop"])
        #expect(json["model"] as? String == "deepseek-v4-pro")
        #expect(json["max_tokens"] as? Int == 256)
        #expect(json["temperature"] as? Double == 0.5)
        #expect(json["top_p"] as? Double == 0.9)
        #expect(json["stop"] as? [String] == ["END"])
    }

    @Test func acceptsArbitraryModelIdentifiers() async throws {
        let (client, transport) = makeClient(status: 200, body: successBody)
        _ = try await client.chat(messages: [.user("Hi")], model: "some-future-model")

        let json = try jsonBody(of: transport.requests.first)
        #expect(json["model"] as? String == "some-future-model")
    }
}

@Suite struct ChatResponseTests {
    @Test func decodesCompletionFields() async throws {
        let (client, _) = makeClient(status: 200, body: successBody)
        let completion = try await client.chat(messages: [.user("Hi")])

        #expect(completion.id == "abc")
        #expect(completion.model == "deepseek-flash")
        #expect(completion.created == 1_700_000_000)
        #expect(completion.choices.count == 1)

        let choice = try #require(completion.choices.first)
        #expect(choice.index == 0)
        #expect(choice.finishReason == .stop)
        #expect(choice.message.content == "Paris")
        #expect(choice.message.reasoningContent == "Thinking.")
    }

    @Test func decodesUsage() async throws {
        let (client, _) = makeClient(status: 200, body: successBody)
        let completion = try await client.chat(messages: [.user("Hi")])

        let usage = try #require(completion.usage)
        #expect(usage.promptTokens == 5)
        #expect(usage.completionTokens == 7)
        #expect(usage.totalTokens == 12)
        #expect(usage.promptCacheHitTokens == 2)
        #expect(usage.promptCacheMissTokens == 3)
        #expect(usage.completionTokensDetails?.reasoningTokens == 4)
    }

    @Test func toleratesMissingOptionalFields() async throws {
        let body = #"{"id":"a","model":"m","created":1,"choices":[{"index":0,"message":{"content":"ok"}}]}"#
        let (client, _) = makeClient(status: 200, body: body)
        let completion = try await client.chat(messages: [.user("Hi")])

        #expect(completion.usage == nil)
        #expect(completion.choices.first?.finishReason == nil)
        #expect(completion.choices.first?.message.reasoningContent == nil)
    }

    @Test func preservesUnknownFinishReasons() async throws {
        let body = #"{"id":"a","model":"m","created":1,"choices":[{"index":0,"finish_reason":"brand_new","message":{"content":"ok"}}]}"#
        let (client, _) = makeClient(status: 200, body: body)
        let completion = try await client.chat(messages: [.user("Hi")])

        #expect(completion.choices.first?.finishReason?.rawValue == "brand_new")
    }

    @Test func chatMapsHTTPErrorsLikeSendPrompt() async {
        let (client, _) = makeClient(status: 429, body: "")
        do {
            _ = try await client.chat(messages: [.user("Hi")])
            Issue.record("Expected an error")
        } catch DeepSeekError.rateLimited {
            // Expected.
        } catch {
            Issue.record("Expected rateLimited, got \(error)")
        }
    }
}

@Suite struct ConfigurationTests {
    @Test func defaultsMatchTheDocumentedEndpoint() {
        let configuration = DeepSeekConfiguration(apiKey: testKey)
        #expect(configuration.baseURL.absoluteString == "https://api.deepseek.com")
        #expect(configuration.timeout == 120)
    }

    @Test func customBaseURLAndTimeoutAreApplied() async throws {
        let configuration = DeepSeekConfiguration(
            apiKey: testKey,
            baseURL: URL(string: "https://api.deepseek.com/beta")!,
            timeout: 30
        )
        let (client, transport) = makeClient(configuration: configuration) { _ in
            httpResponse(status: 200, body: successBody)
        }
        _ = try await client.chat(messages: [.user("Hi")])

        let request = try #require(transport.requests.first)
        #expect(request.url?.absoluteString == "https://api.deepseek.com/beta/chat/completions")
        #expect(request.timeoutInterval == 30)
    }

    @Test func descriptionsAndDumpsRedactTheAPIKey() {
        let configuration = DeepSeekConfiguration(apiKey: testKey)
        var dumped = ""
        dump(configuration, to: &dumped)

        #expect(!String(describing: configuration).contains(testKey))
        #expect(!String(reflecting: configuration).contains(testKey))
        #expect(!dumped.contains(testKey))
        #expect(String(describing: configuration).contains("<redacted>"))
    }
}
