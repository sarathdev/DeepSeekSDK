import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import DeepSeekSDK

private let weatherSchema: JSONValue = [
    "type": "object",
    "properties": [
        "location": ["type": "string", "description": "A city name"],
    ],
    "required": ["location"],
]

private let weatherTool = Tool.function(
    name: "get_weather",
    description: "Get the current weather for a city.",
    parameters: weatherSchema
)

private let toolCallBody = #"""
{"id":"t1","object":"chat.completion","created":1,"model":"deepseek-flash",
 "choices":[{"index":0,"finish_reason":"tool_calls",
   "message":{"role":"assistant","content":null,"reasoning_content":"I need the weather.",
     "tool_calls":[{"id":"call_1","type":"function",
       "function":{"name":"get_weather","arguments":"{\"location\":\"Paris\"}"}}]}}]}
"""#

private struct WeatherArguments: Decodable, Equatable {
    let location: String
}

private func sentJSON(for request: ChatCompletionRequest) async throws -> [String: Any] {
    let (client, transport) = makeClient(status: 200, body: successBody)
    _ = try await client.chat(request)
    return try jsonBody(of: transport.requests.first)
}

@Suite struct ToolRequestTests {
    @Test func omitsToolFieldsByDefault() async throws {
        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.user("Hi")]))

        #expect(json["tools"] == nil)
        #expect(json["tool_choice"] == nil)
    }

    @Test func serializesFunctionTool() async throws {
        let request = ChatCompletionRequest(messages: [.user("Weather in Paris?")], tools: [weatherTool])
        let json = try await sentJSON(for: request)

        let tools = try #require(json["tools"] as? [[String: Any]])
        #expect(tools.count == 1)
        #expect(tools.first?["type"] as? String == "function")

        let function = try #require(tools.first?["function"] as? [String: Any])
        #expect(Set(function.keys) == ["name", "description", "parameters"])
        #expect(function["name"] as? String == "get_weather")
        #expect(function["description"] as? String == "Get the current weather for a city.")

        let parameters = try #require(function["parameters"] as? [String: Any])
        #expect(parameters["type"] as? String == "object")
        #expect(parameters["required"] as? [String] == ["location"])
        let properties = try #require(parameters["properties"] as? [String: [String: String]])
        #expect(properties["location"] == ["type": "string", "description": "A city name"])
    }

    @Test func serializesStrictFlagWhenSet() async throws {
        let tool = Tool.function(name: "ping", strict: true)
        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.user("Hi")], tools: [tool]))

        let tools = try #require(json["tools"] as? [[String: Any]])
        let function = try #require(tools.first?["function"] as? [String: Any])
        #expect(Set(function.keys) == ["name", "strict"])
        #expect(function["strict"] as? Bool == true)
    }

    @Test(arguments: [
        (ToolChoice.off, "none"),
        (ToolChoice.auto, "auto"),
        (ToolChoice.required, "required"),
    ])
    func serializesSimpleToolChoice(choice: ToolChoice, expected: String) async throws {
        let request = ChatCompletionRequest(messages: [.user("Hi")], tools: [weatherTool], toolChoice: choice)
        let json = try await sentJSON(for: request)

        #expect(json["tool_choice"] as? String == expected)
    }

    @Test func serializesNamedToolChoice() async throws {
        let request = ChatCompletionRequest(
            messages: [.user("Hi")],
            tools: [weatherTool],
            toolChoice: .function(name: "get_weather")
        )
        let json = try await sentJSON(for: request)

        let choice = try #require(json["tool_choice"] as? [String: Any])
        #expect(choice["type"] as? String == "function")
        #expect(choice["function"] as? [String: String] == ["name": "get_weather"])
    }

    @Test func requestWithToolsRoundTripsThroughJSON() throws {
        let request = ChatCompletionRequest(
            messages: [.user("Hi")],
            tools: [weatherTool],
            toolChoice: .function(name: "get_weather")
        )
        let data = try JSONEncoder().encode(request)
        let decoded = try JSONDecoder().decode(ChatCompletionRequest.self, from: data)

        #expect(decoded == request)
    }
}

@Suite struct ToolResponseTests {
    @Test func decodesToolCalls() async throws {
        let (client, _) = makeClient(status: 200, body: toolCallBody)
        let completion = try await client.chat(messages: [.user("Weather in Paris?")])

        let choice = try #require(completion.choices.first)
        #expect(choice.finishReason == .toolCalls)
        #expect(choice.message.content == nil)

        let call = try #require(choice.message.toolCalls?.first)
        #expect(choice.message.toolCalls?.count == 1)
        #expect(call.id == "call_1")
        #expect(call.type == "function")
        #expect(call.function.name == "get_weather")
        #expect(call.function.arguments == #"{"location":"Paris"}"#)
    }

    @Test func decodesTypedArguments() throws {
        let call = ToolCall.FunctionCall(name: "get_weather", arguments: #"{"location":"Paris"}"#)
        let arguments = try call.decodeArguments(as: WeatherArguments.self)

        #expect(arguments == WeatherArguments(location: "Paris"))
    }

    @Test func invalidArgumentsThrowDecodingError() {
        let call = ToolCall.FunctionCall(name: "get_weather", arguments: "{not json")

        #expect(throws: DecodingError.self) {
            _ = try call.decodeArguments(as: WeatherArguments.self)
        }
    }

    @Test func plainRepliesHaveNoToolCalls() async throws {
        let (client, _) = makeClient(status: 200, body: successBody)
        let completion = try await client.chat(messages: [.user("Hi")])

        #expect(completion.choices.first?.message.toolCalls == nil)
    }

    @Test func decodesStreamedToolCallFragments() async throws {
        let body = [
            #"data: {"id":"s","created":1,"model":"m","choices":[{"index":0,"delta":{"role":"assistant","content":null,"tool_calls":[{"index":0,"id":"call_1","type":"function","function":{"name":"get_weather","arguments":""}}]},"finish_reason":null}]}"#,
            #"data: {"id":"s","created":1,"model":"m","choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"function":{"arguments":"{\"location\":"}}]},"finish_reason":null}]}"#,
            #"data: {"id":"s","created":1,"model":"m","choices":[{"index":0,"delta":{"tool_calls":[{"index":0,"function":{"arguments":"\"Paris\"}"}}]},"finish_reason":null}]}"#,
            #"data: {"id":"s","created":1,"model":"m","choices":[{"index":0,"delta":{"content":""},"finish_reason":"tool_calls"}]}"#,
            "data: [DONE]",
        ].joined(separator: "\n")
        let (client, _) = makeClient(status: 200, body: body)

        var fragments: [ChatCompletionChunk.ToolCallDelta] = []
        var finishReason: FinishReason?
        for try await chunk in client.chatStream(messages: [.user("Weather in Paris?")]) {
            fragments += chunk.choices.first?.delta.toolCalls ?? []
            finishReason = chunk.choices.first?.finishReason ?? finishReason
        }

        #expect(fragments.count == 3)
        #expect(fragments.allSatisfy { $0.index == 0 })
        #expect(fragments.first?.id == "call_1")
        #expect(fragments.first?.function?.name == "get_weather")
        #expect(fragments.compactMap { $0.function?.arguments }.joined() == #"{"location":"Paris"}"#)
        #expect(finishReason == .toolCalls)
    }
}

@Suite struct ToolConversationTests {
    @Test func toolMessageSerializesRoleContentAndCallID() async throws {
        let request = ChatCompletionRequest(messages: [.tool("18°C, sunny", toolCallID: "call_1")])
        let json = try await sentJSON(for: request)

        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages == [["role": "tool", "content": "18°C, sunny", "tool_call_id": "call_1"]])
    }

    @Test func assistantMessageFromCompletionKeepsToolCallsAndReasoning() async throws {
        let (client, _) = makeClient(status: 200, body: toolCallBody)
        let completion = try await client.chat(messages: [.user("Weather in Paris?")])
        let reply = try #require(completion.choices.first?.message)

        let json = try await sentJSON(for: ChatCompletionRequest(messages: [.assistant(reply)]))
        let message = try #require((json["messages"] as? [[String: Any]])?.first)

        #expect(Set(message.keys) == ["role", "reasoning_content", "tool_calls"])
        #expect(message["role"] as? String == "assistant")
        #expect(message["reasoning_content"] as? String == "I need the weather.")

        let call = try #require((message["tool_calls"] as? [[String: Any]])?.first)
        #expect(call["id"] as? String == "call_1")
        #expect(call["type"] as? String == "function")
        let function = try #require(call["function"] as? [String: String])
        #expect(function == ["name": "get_weather", "arguments": #"{"location":"Paris"}"#])
    }

    @Test func completesAFullToolCallRoundTrip() async throws {
        // The mock answers with a tool call first, then with the final reply
        // once the request contains a tool result.
        let (client, transport) = makeClient { request in
            let sent = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
            let body = sent.contains("\"tool_call_id\"") ? successBody : toolCallBody
            return httpResponse(status: 200, body: body)
        }

        var messages: [ChatMessage] = [.user("Weather in Paris?")]
        let first = try await client.chat(ChatCompletionRequest(messages: messages, tools: [weatherTool]))
        let reply = try #require(first.choices.first?.message)
        let call = try #require(reply.toolCalls?.first)

        messages.append(.assistant(reply))
        messages.append(.tool("18°C, sunny", toolCallID: call.id))
        let second = try await client.chat(ChatCompletionRequest(messages: messages, tools: [weatherTool]))

        #expect(second.choices.first?.message.content == "Paris")
        #expect(second.choices.first?.finishReason == .stop)
        #expect(transport.requests.count == 2)

        let json = try jsonBody(of: transport.requests.last)
        let sentMessages = try #require(json["messages"] as? [[String: Any]])
        #expect(sentMessages.map { $0["role"] as? String } == ["user", "assistant", "tool"])
        #expect(sentMessages[1]["reasoning_content"] as? String == "I need the weather.")
        #expect(sentMessages[2]["tool_call_id"] as? String == "call_1")
        #expect((json["tools"] as? [[String: Any]])?.count == 1)
    }
}

@Suite struct JSONValueTests {
    @Test func literalsBuildTheExpectedCases() {
        let value: JSONValue = ["a": 1, "b": 2.5, "c": "x", "d": true, "e": nil, "f": [1, "two"]]

        #expect(value == .object([
            "a": .number(1),
            "b": .number(2.5),
            "c": .string("x"),
            "d": .bool(true),
            "e": .null,
            "f": .array([.number(1), .string("two")]),
        ]))
    }

    @Test func literalsCanBePassedDirectlyAsToolParameters() {
        let tool = Tool.function(
            name: "echo",
            parameters: ["type": "object", "properties": ["text": ["type": "string"]]]
        )

        #expect(tool.definition?.parameters == .object([
            "type": .string("object"),
            "properties": .object(["text": .object(["type": .string("string")])]),
        ]))
    }

    @Test func roundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(weatherSchema)
        let decoded = try JSONDecoder().decode(JSONValue.self, from: data)

        #expect(decoded == weatherSchema)
    }

    @Test func decodesEachJSONType() throws {
        let json = #"{"n":null,"b":false,"i":3,"d":1.5,"s":"hi","a":[true],"o":{"k":"v"}}"#
        let decoded = try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8))

        #expect(decoded == .object([
            "n": .null,
            "b": .bool(false),
            "i": .number(3),
            "d": .number(1.5),
            "s": .string("hi"),
            "a": .array([.bool(true)]),
            "o": .object(["k": .string("v")]),
        ]))
    }
}
