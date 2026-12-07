/// Switches the model's thinking mode on or off.
///
/// When set, this takes precedence over ``ReasoningEffort``. When both are
/// left unset, the API enables thinking.
public struct ThinkingMode: Codable, Hashable, Sendable {
    public let type: String

    public init(type: String) {
        self.type = type
    }

    public static let enabled = ThinkingMode(type: "enabled")
    public static let disabled = ThinkingMode(type: "disabled")
}

/// How much effort the model spends thinking.
///
/// This is an open set: pass `ReasoningEffort(rawValue:)` for a level the
/// SDK does not list.
public struct ReasoningEffort: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    /// Disables thinking. Sent to the API as `"none"`.
    ///
    /// Named `off` because `.none` on an optional parameter means `nil`,
    /// which would silently leave thinking at the API default.
    public static let off = ReasoningEffort(rawValue: "none")
    public static let low = ReasoningEffort(rawValue: "low")
    /// The API's default level.
    public static let high = ReasoningEffort(rawValue: "high")
    public static let max = ReasoningEffort(rawValue: "max")
}
