/// The response to a non-streaming chat completion request.
public struct ChatCompletion: Codable, Hashable, Sendable {
    public struct Choice: Codable, Hashable, Sendable {
        public let index: Int
        public let message: Message
        /// Why generation stopped, when the API reports it.
        public let finishReason: FinishReason?

        enum CodingKeys: String, CodingKey {
            case index
            case message
            case finishReason = "finish_reason"
        }
    }

    /// The assistant message produced by the model.
    public struct Message: Codable, Hashable, Sendable {
        /// The reply text. `nil` when the model produced no answer.
        public let content: String?
        /// The model's chain of thought. Present only in thinking mode.
        public let reasoningContent: String?
        /// The functions the model wants you to run, if any.
        public let toolCalls: [ToolCall]?

        enum CodingKeys: String, CodingKey {
            case content
            case reasoningContent = "reasoning_content"
            case toolCalls = "tool_calls"
        }
    }

    public let id: String
    /// The model that produced the completion.
    public let model: String
    /// Creation time, in seconds since the Unix epoch.
    public let created: Int
    public let choices: [Choice]
    public let usage: Usage?
}

/// Why the model stopped generating.
///
/// This is an open set: values the SDK does not know about are preserved in
/// ``rawValue`` rather than failing to decode.
public struct FinishReason: RawRepresentable, Hashable, Sendable, Codable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// The model finished naturally or hit a stop sequence.
    public static let stop = FinishReason(rawValue: "stop")
    /// `max_tokens` or the context limit was reached.
    public static let length = FinishReason(rawValue: "length")
    /// Content was omitted by a content filter.
    public static let contentFilter = FinishReason(rawValue: "content_filter")
    /// The model called a tool.
    public static let toolCalls = FinishReason(rawValue: "tool_calls")
    /// Generation was interrupted by inference resource limits.
    public static let insufficientSystemResource = FinishReason(rawValue: "insufficient_system_resource")
    /// Generation was interrupted.
    public static let aborted = FinishReason(rawValue: "aborted")
}

/// Token accounting for a request.
public struct Usage: Codable, Hashable, Sendable {
    public struct CompletionTokensDetails: Codable, Hashable, Sendable {
        /// Tokens spent on reasoning in thinking mode.
        public let reasoningTokens: Int?

        enum CodingKeys: String, CodingKey {
            case reasoningTokens = "reasoning_tokens"
        }
    }

    public let promptTokens: Int
    public let completionTokens: Int
    public let totalTokens: Int
    /// Prompt tokens served from the context cache.
    public let promptCacheHitTokens: Int?
    /// Prompt tokens not served from the context cache.
    public let promptCacheMissTokens: Int?
    public let completionTokensDetails: CompletionTokensDetails?

    enum CodingKeys: String, CodingKey {
        case promptTokens = "prompt_tokens"
        case completionTokens = "completion_tokens"
        case totalTokens = "total_tokens"
        case promptCacheHitTokens = "prompt_cache_hit_tokens"
        case promptCacheMissTokens = "prompt_cache_miss_tokens"
        case completionTokensDetails = "completion_tokens_details"
    }
}
