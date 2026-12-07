/// One message in a chat conversation.
///
/// ```swift
/// let messages: [ChatMessage] = [
///     .system("You are a helpful assistant."),
///     .user("Explain Swift concurrency."),
/// ]
/// ```
public struct ChatMessage: Codable, Hashable, Sendable {
    public enum Role: String, Codable, Hashable, Sendable {
        case system
        case user
        case assistant
        case tool
    }

    public var role: Role
    /// The message text. `nil` only for an assistant message that consists
    /// of tool calls.
    public var content: String?
    /// The assistant's chain of thought from an earlier turn.
    ///
    /// When a request includes tools, the API requires this to be sent back
    /// for every previous assistant turn. Without tools the API ignores it.
    public var reasoningContent: String?
    /// The tool calls an assistant message made.
    public var toolCalls: [ToolCall]?
    /// For a tool message, the ``ToolCall/id`` it answers.
    public var toolCallID: String?

    public init(
        role: Role,
        content: String?,
        reasoningContent: String? = nil,
        toolCalls: [ToolCall]? = nil,
        toolCallID: String? = nil
    ) {
        self.role = role
        self.content = content
        self.reasoningContent = reasoningContent
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
    }

    /// Instructions that set the assistant's behaviour.
    public static func system(_ content: String) -> ChatMessage {
        ChatMessage(role: .system, content: content)
    }

    /// A message from the end user.
    public static func user(_ content: String) -> ChatMessage {
        ChatMessage(role: .user, content: content)
    }

    /// An earlier reply from the model, included to continue a conversation.
    public static func assistant(_ content: String) -> ChatMessage {
        ChatMessage(role: .assistant, content: content)
    }

    /// The model's reply from a completion, carried over unchanged.
    ///
    /// Use this form when the request has tools: it keeps the tool calls and
    /// the reasoning that the API needs to see again on the next request.
    public static func assistant(_ message: ChatCompletion.Message) -> ChatMessage {
        ChatMessage(
            role: .assistant,
            content: message.content,
            reasoningContent: message.reasoningContent,
            toolCalls: message.toolCalls
        )
    }

    /// The result of running a tool the model asked for.
    ///
    /// - Parameters:
    ///   - content: The function's result, as text or serialized JSON.
    ///   - toolCallID: The ``ToolCall/id`` this result answers.
    public static func tool(_ content: String, toolCallID: String) -> ChatMessage {
        ChatMessage(role: .tool, content: content, toolCallID: toolCallID)
    }

    enum CodingKeys: String, CodingKey {
        case role
        case content
        case reasoningContent = "reasoning_content"
        case toolCalls = "tool_calls"
        case toolCallID = "tool_call_id"
    }
}
