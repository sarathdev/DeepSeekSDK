import Foundation

/// A tool the model may call.
///
/// The model never runs a tool itself. It returns a ``ToolCall``; your code
/// runs the function and sends the result back as a
/// ``ChatMessage/tool(_:toolCallID:)`` message.
public struct Tool: Codable, Hashable, Sendable {
    /// A function's name, purpose and parameters.
    public struct FunctionDefinition: Codable, Hashable, Sendable {
        /// Letters, digits, `_` and `-`, up to 128 characters.
        public var name: String
        /// Tells the model what the function does and when to call it.
        public var description: String?
        /// A JSON Schema object describing the arguments. `nil` means the
        /// function takes no arguments.
        public var parameters: JSONValue?
        /// Beta: makes the model follow the schema exactly. Requires the beta
        /// base URL, `https://api.deepseek.com/beta`.
        public var strict: Bool?

        public init(
            name: String,
            description: String? = nil,
            parameters: JSONValue? = nil,
            strict: Bool? = nil
        ) {
            self.name = name
            self.description = description
            self.parameters = parameters
            self.strict = strict
        }
    }

    public var type: String
    public var definition: FunctionDefinition?

    public init(type: String, definition: FunctionDefinition? = nil) {
        self.type = type
        self.definition = definition
    }

    /// A function tool.
    public static func function(
        name: String,
        description: String? = nil,
        parameters: JSONValue? = nil,
        strict: Bool? = nil
    ) -> Tool {
        Tool(
            type: "function",
            definition: FunctionDefinition(
                name: name,
                description: description,
                parameters: parameters,
                strict: strict
            )
        )
    }

    enum CodingKeys: String, CodingKey {
        case type
        case definition = "function"
    }
}

/// Controls whether the model calls a tool.
///
/// In thinking mode, which is the API's default, the API rejects
/// ``required`` and ``function(name:)`` with HTTP 400.
public enum ToolChoice: Hashable, Sendable {
    /// The model must not call a tool. Sent to the API as `"none"`.
    ///
    /// Named `off` because `.none` on an optional parameter means `nil`.
    case off
    /// The model decides. This is the API's default when tools are given.
    case auto
    /// The model must call at least one tool.
    case required
    /// The model must call the named function.
    case function(name: String)
}

extension ToolChoice: Codable {
    private struct NamedFunction: Codable {
        struct Name: Codable {
            let name: String
        }

        let type: String
        let function: Name
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let value = try? container.decode(String.self) {
            switch value {
            case "none":
                self = .off
            case "auto":
                self = .auto
            case "required":
                self = .required
            default:
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Unknown tool choice \"\(value)\"."
                )
            }
        } else {
            let named = try container.decode(NamedFunction.self)
            self = .function(name: named.function.name)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .off:
            try container.encode("none")
        case .auto:
            try container.encode("auto")
        case .required:
            try container.encode("required")
        case .function(let name):
            try container.encode(NamedFunction(type: "function", function: .init(name: name)))
        }
    }
}

/// A request from the model to run one of your functions.
public struct ToolCall: Codable, Hashable, Sendable {
    public struct FunctionCall: Codable, Hashable, Sendable {
        public var name: String
        /// The arguments as a JSON string. The model can produce invalid
        /// JSON or arguments outside your schema, so validate before use.
        public var arguments: String

        public init(name: String, arguments: String) {
            self.name = name
            self.arguments = arguments
        }

        /// Decodes ``arguments`` into your own type.
        ///
        /// - Throws: `DecodingError` when the arguments are not valid JSON
        ///   or do not match `type`.
        public func decodeArguments<T: Decodable>(as type: T.Type = T.self) throws -> T {
            try JSONDecoder().decode(type, from: Data(arguments.utf8))
        }
    }

    /// Identifies this call. Send it back as the tool message's `toolCallID`.
    public var id: String
    public var type: String
    public var function: FunctionCall

    public init(id: String, type: String = "function", function: FunctionCall) {
        self.id = id
        self.type = type
        self.function = function
    }
}
