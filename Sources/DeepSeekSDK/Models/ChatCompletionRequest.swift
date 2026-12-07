/// The body of a chat completion request.
///
/// Parameters left as `nil` are omitted, so the API's defaults apply.
public struct ChatCompletionRequest: Codable, Hashable, Sendable {
    public var model: DeepSeekModel
    /// The conversation so far. The API requires at least one message.
    public var messages: [ChatMessage]
    /// The maximum number of tokens the model may generate.
    public var maxTokens: Int?
    /// Sampling temperature, 0 to 2. The API ignores it in thinking mode,
    /// which is the default mode.
    public var temperature: Double?
    /// Nucleus sampling threshold. Whether the API honours it depends on the
    /// model and on whether thinking mode is active.
    public var topP: Double?
    /// Up to 16 sequences at which generation stops.
    public var stop: [String]?
    /// Turns thinking mode on or off. Overrides ``reasoningEffort``.
    public var thinking: ThinkingMode?
    /// How much effort the model spends thinking.
    public var reasoningEffort: ReasoningEffort?
    /// Set to ``ResponseFormat/jsonObject`` for JSON output.
    public var responseFormat: ResponseFormat?
    /// The functions the model may call.
    public var tools: [Tool]?
    /// Whether the model may, must, or must not call a tool.
    public var toolChoice: ToolChoice?

    public init(
        model: DeepSeekModel = .flash,
        messages: [ChatMessage],
        maxTokens: Int? = nil,
        temperature: Double? = nil,
        topP: Double? = nil,
        stop: [String]? = nil,
        thinking: ThinkingMode? = nil,
        reasoningEffort: ReasoningEffort? = nil,
        responseFormat: ResponseFormat? = nil,
        tools: [Tool]? = nil,
        toolChoice: ToolChoice? = nil
    ) {
        self.model = model
        self.messages = messages
        self.maxTokens = maxTokens
        self.temperature = temperature
        self.topP = topP
        self.stop = stop
        self.thinking = thinking
        self.reasoningEffort = reasoningEffort
        self.responseFormat = responseFormat
        self.tools = tools
        self.toolChoice = toolChoice
    }

    enum CodingKeys: String, CodingKey {
        case model
        case messages
        case maxTokens = "max_tokens"
        case temperature
        case topP = "top_p"
        case stop
        case thinking
        case reasoningEffort = "reasoning_effort"
        case responseFormat = "response_format"
        case tools
        case toolChoice = "tool_choice"
    }
}
