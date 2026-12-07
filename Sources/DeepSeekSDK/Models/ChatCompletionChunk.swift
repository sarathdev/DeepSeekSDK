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
        /// Fragments of the tool calls the model is making.
        public let toolCalls: [ToolCallDelta]?

        enum CodingKeys: String, CodingKey {
            case content
            case reasoningContent = "reasoning_content"
            case toolCalls = "tool_calls"
        }
    }

    /// A fragment of one tool call.
    ///
    /// The first fragment for an ``index`` carries the call's `id`, `type`
    /// and function name. Later fragments carry only more of the arguments
    /// string; concatenate them in order.
    public struct ToolCallDelta: Codable, Hashable, Sendable {
        public struct FunctionDelta: Codable, Hashable, Sendable {
            public let name: String?
            public let arguments: String?
        }

        /// Which tool call this fragment belongs to.
        public let index: Int
        public let id: String?
        public let type: String?
        public let function: FunctionDelta?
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
