/// A chat completion request body with `"stream": true` added.
struct StreamingChatBody: Encodable {
    let request: ChatCompletionRequest

    private enum CodingKeys: String, CodingKey {
        case stream
    }

    func encode(to encoder: any Encoder) throws {
        try request.encode(to: encoder)
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(true, forKey: .stream)
    }
}
