import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DeepSeekSDK

let testKey = "test-key-123"

let successBody = #"""
{"id":"abc","object":"chat.completion","created":1700000000,"model":"deepseek-flash",
 "system_fingerprint":"fp_1",
 "choices":[{"index":0,"finish_reason":"stop","logprobs":null,
   "message":{"role":"assistant","content":"Paris","reasoning_content":"Thinking."}}],
 "usage":{"prompt_tokens":5,"completion_tokens":7,"total_tokens":12,
   "prompt_cache_hit_tokens":2,"prompt_cache_miss_tokens":3,
   "prompt_tokens_details":{"cached_tokens":2},
   "completion_tokens_details":{"reasoning_tokens":4}}}
"""#

func makeClient(
    configuration: DeepSeekConfiguration = DeepSeekConfiguration(apiKey: testKey),
    streamFailure: (any Error)? = nil,
    handler: @escaping MockTransport.Handler
) -> (DeepSeekClient, MockTransport) {
    let transport = MockTransport(streamFailure: streamFailure, handler: handler)
    return (DeepSeekClient(configuration: configuration, transport: transport), transport)
}

func makeClient(status: Int, body: String) -> (DeepSeekClient, MockTransport) {
    makeClient { _ in httpResponse(status: status, body: body) }
}

/// Runs a prompt that is expected to fail and returns the error it threw.
func failure(of client: DeepSeekClient) async -> (any Error)? {
    do {
        _ = try await client.sendPrompt("Hi")
        return nil
    } catch {
        return error
    }
}

/// Decodes the JSON body of a recorded request into a dictionary.
func jsonBody(of request: URLRequest?) throws -> [String: Any] {
    guard let data = request?.httpBody,
          let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw CocoaError(.coderReadCorrupt)
    }
    return json
}
