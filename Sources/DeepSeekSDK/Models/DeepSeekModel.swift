/// The identifier of a DeepSeek model.
///
/// Use the constants for the currently documented models, or a string
/// literal for any other identifier: `let model: DeepSeekModel = "my-model"`.
public struct DeepSeekModel: RawRepresentable, Hashable, Sendable, Codable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        self.rawValue = value
    }

    /// `deepseek-flash`
    public static let flash: DeepSeekModel = "deepseek-flash"
    /// `deepseek-v4-pro`
    public static let v4Pro: DeepSeekModel = "deepseek-v4-pro"
}
