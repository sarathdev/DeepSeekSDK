# DeepSeekSDK

A lightweight Swift package for the [DeepSeek API](https://api-docs.deepseek.com/). It has no third-party dependencies.

## Status

The SDK supports chat completions, streaming and non-streaming: multi-turn conversations, model selection, generation parameters, thinking controls, JSON output, usage statistics and finish reasons. Tool calling, image input and the beta endpoints are not implemented yet.

## Requirements

- Swift 6.0+ (Xcode 16+)
- iOS 15, macOS 12, tvOS 15, watchOS 8, visionOS 1 or later

## Installation

Add the package with Swift Package Manager. There is no tagged release yet, so depend on the `main` branch:

```swift
dependencies: [
    .package(url: "https://github.com/sarathdev/DeepSeekSDK.git", branch: "main")
]
```

In Xcode: **File > Add Package Dependencies…**, enter the repository URL, and choose the `main` branch.

## Usage

```swift
import DeepSeekSDK

let client = DeepSeekClient(apiKey: apiKey)

let completion = try await client.chat(messages: [
    .system("You are a helpful assistant."),
    .user("What is the capital of France?"),
])
print(completion.choices.first?.message.content ?? "")
```

Load the API key from secure storage rather than hardcoding it. The SDK sends it only in the `Authorization` header and never logs it.

### Multi-turn conversations

The API is stateless, so send the whole conversation each time:

```swift
var messages: [ChatMessage] = [.user("What is the capital of France?")]
let first = try await client.chat(messages: messages)

messages.append(.assistant(first.choices.first?.message.content ?? ""))
messages.append(.user("And of Italy?"))
let second = try await client.chat(messages: messages)
```

### Streaming

```swift
var reply = ""
for try await chunk in client.chatStream(messages: [.user("Tell me a short story.")]) {
    if let text = chunk.choices.first?.delta.content {
        reply += text
        print(text, terminator: "")
    }
}
```

`chatStream` also accepts a `ChatCompletionRequest`. In thinking mode the model's reasoning arrives first, as `delta.reasoningContent`. The last chunk carries `usage`. Breaking out of the loop or cancelling the surrounding task cancels the request.

### Models and parameters

```swift
let request = ChatCompletionRequest(
    model: .v4Pro,               // default is .flash
    messages: [.user("Summarise Swift concurrency in one paragraph.")],
    maxTokens: 500,
    temperature: 0.7,
    topP: nil,
    stop: nil
)
let completion = try await client.chat(request)

print(completion.choices.first?.finishReason?.rawValue ?? "")
print(completion.usage?.totalTokens ?? 0)
```

Parameters left as `nil` are omitted and the API's defaults apply. Any model identifier can be passed as a string literal: `model: "some-model-id"`.

### Thinking mode

DeepSeek enables thinking mode by default. In that mode the API ignores `temperature`, and the model's reasoning is returned as `message.reasoningContent`.

```swift
// Turn thinking off for a faster, cheaper reply.
let fast = ChatCompletionRequest(messages: messages, thinking: .disabled)

// Or keep it on and choose the effort: .low, .high (default) or .max.
let deep = ChatCompletionRequest(model: .v4Pro, messages: messages, reasoningEffort: .max)
```

`thinking` takes precedence over `reasoningEffort`. `reasoningEffort: .off` also disables thinking.

### JSON output

```swift
let request = ChatCompletionRequest(
    messages: [
        .system("Reply with a JSON object with the keys \"city\" and \"country\"."),
        .user("Where is the Eiffel Tower?"),
    ],
    responseFormat: .jsonObject
)
let json = try await client.chat(request).choices.first?.message.content
```

The API requires the prompt itself to ask for JSON. A reply cut off by the token limit may be incomplete JSON.

### Configuration

```swift
let configuration = DeepSeekConfiguration(
    apiKey: apiKey,
    baseURL: URL(string: "https://api.deepseek.com")!,   // default
    timeout: 120                                          // seconds, default
)
let client = DeepSeekClient(configuration: configuration, session: .shared)
```

### Single prompt

```swift
let answer = try await client.sendPrompt("What is the capital of France?")
```

A completion-handler variant is also available. Its handler runs on a background executor, and cancelling the returned task cancels the request:

```swift
let task = client.sendPrompt("What is the capital of France?") { result in
    switch result {
    case .success(let answer):
        print(answer)
    case .failure(let error):
        print(error.localizedDescription)
    }
}
```

## Error handling

Failures are reported as `DeepSeekError`:

| Case | Meaning |
|---|---|
| `missingAPIKey` | The API key is empty. No request was sent. |
| `invalidAPIKey` | HTTP 401. |
| `insufficientBalance` | HTTP 402. |
| `invalidRequest` | HTTP 400 or 422. |
| `rateLimited` | HTTP 429. |
| `serverError` | HTTP 5xx. |
| `unexpectedStatus` | Any other non-success status. |
| `networkError` | No HTTP response (offline, timeout, TLS failure). |
| `invalidResponse` | A success response that could not be decoded. |
| `emptyContent` | A success response with no reply text. |

A cancelled request throws `CancellationError`.

## Testing

```sh
swift test
```

The tests use a mock transport. They make no network calls and need no API key.

## Contributing

1. Fork the repository.
2. Create a branch for your feature or bug fix.
3. Open a pull request describing the change.

## Support

Open an issue on [GitHub](https://github.com/sarathdev/DeepSeekSDK/issues).

## Contact

- Email: [sskumbalath@gmail.com](mailto:sskumbalath@gmail.com)
- LinkedIn: https://www.linkedin.com/in/sarath-sasi-ios/
- Stack Overflow: https://stackoverflow.com/users/4264233/sarath-sasi

## License

Released under the MIT License. See [LICENSE](LICENSE).
