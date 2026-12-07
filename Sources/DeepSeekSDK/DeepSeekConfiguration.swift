import Foundation

/// Connection settings for ``DeepSeekClient``.
public struct DeepSeekConfiguration: Sendable {
    /// The documented OpenAI-compatible base URL, `https://api.deepseek.com`.
    public static let defaultBaseURL = URL(string: "https://api.deepseek.com")!
    /// The default idle timeout for a request, in seconds.
    public static let defaultTimeout: TimeInterval = 120

    /// Your DeepSeek API key. Sent only in the `Authorization` header.
    public var apiKey: String
    /// The URL that endpoint paths such as `chat/completions` are appended to.
    ///
    /// Change this to reach the beta endpoint (`https://api.deepseek.com/beta`)
    /// or a compatible gateway.
    public var baseURL: URL
    /// How long a request may go without receiving data before it fails.
    public var timeout: TimeInterval

    public init(
        apiKey: String,
        baseURL: URL = DeepSeekConfiguration.defaultBaseURL,
        timeout: TimeInterval = DeepSeekConfiguration.defaultTimeout
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.timeout = timeout
    }
}

// Printing, logging or dumping a configuration must never reveal the API key.
extension DeepSeekConfiguration: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String {
        "DeepSeekConfiguration(apiKey: <redacted>, baseURL: \(baseURL.absoluteString), timeout: \(timeout))"
    }

    public var debugDescription: String { description }

    public var customMirror: Mirror {
        Mirror(
            self,
            children: ["apiKey": "<redacted>", "baseURL": baseURL, "timeout": timeout],
            displayStyle: .struct
        )
    }
}
