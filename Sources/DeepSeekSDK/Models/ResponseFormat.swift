/// The format the model must produce its reply in.
public struct ResponseFormat: Codable, Hashable, Sendable {
    public let type: String

    public init(type: String) {
        self.type = type
    }

    /// Plain text. This is the API's default.
    public static let text = ResponseFormat(type: "text")
    /// A single JSON object.
    ///
    /// The API requires that a system or user message also tells the model
    /// to produce JSON. If the reply is cut off by the token limit, the JSON
    /// may be incomplete.
    public static let jsonObject = ResponseFormat(type: "json_object")
}
