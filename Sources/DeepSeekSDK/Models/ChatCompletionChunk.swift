/// One event of a streamed chat completion.
///
/// Concatenate ``Delta/content`` across chunks to build the full reply.
public struct ChatCompletionChunk: Codable, Hashable, Sendable {
    public struct Choice: Codable, Hashable, Sendable {
        public let index: Int
        public let delta: Delta
        /// Set on the chunk that ends the choice, otherwise `nil`.
        public let finishReason: FinishReason?

        enum CodingKeys: String, CodingKey {
            case index
            case delta
            case finishReason = "finish_reason"
        }
    }

    /// The text added by this chunk.
    public struct Delta: Codable, Hashable, Sendable {
        /// A fragment of the reply text.
        public let content: String?
        /// A fragment of the model's chain of thought, in thinking mode.
        public let reasoningContent: String?

        enum CodingKeys: String, CodingKey {
            case content
            case reasoningContent = "reasoning_content"
        }
    }

    /// The completion's identifier, the same on every chunk.
    public let id: String
    public let model: String
    /// Creation time, in seconds since the Unix epoch.
    public let created: Int
    public let choices: [Choice]
    /// Token totals. Present on the last chunk of the stream.
    public let usage: Usage?
}
