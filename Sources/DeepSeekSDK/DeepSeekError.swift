import Foundation

/// An error thrown by ``DeepSeekClient``.
///
/// Messages come from the API's response body or the underlying network
/// error. They never contain the API key.
public enum DeepSeekError: Error, Sendable {
    /// The client was created with an empty API key. No request was sent.
    case missingAPIKey
    /// HTTP 401: the API rejected the key.
    case invalidAPIKey(message: String?)
    /// HTTP 402: the account has run out of balance.
    case insufficientBalance(message: String?)
    /// HTTP 400 or 422: the request body or its parameters were rejected.
    case invalidRequest(statusCode: Int, message: String?)
    /// HTTP 429: too many requests, or the concurrency limit was reached.
    case rateLimited(message: String?)
    /// HTTP 5xx: the server failed or is overloaded. Retrying later may work.
    case serverError(statusCode: Int, message: String?)
    /// Any other non-success HTTP status.
    case unexpectedStatus(statusCode: Int, message: String?)
    /// The request never produced an HTTP response (offline, timeout, TLS…).
    case networkError(any Error)
    /// A success response whose body could not be decoded.
    case invalidResponse(String)
    /// A success response with no reply text, for example because the token
    /// limit was reached before the model produced an answer.
    case emptyContent(finishReason: String?)
}

extension DeepSeekError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "The DeepSeek API key is empty."
        case .invalidAPIKey(let message):
            return Self.describe("Authentication failed (HTTP 401)", message)
        case .insufficientBalance(let message):
            return Self.describe("Insufficient account balance (HTTP 402)", message)
        case .invalidRequest(let statusCode, let message):
            return Self.describe("The request was rejected (HTTP \(statusCode))", message)
        case .rateLimited(let message):
            return Self.describe("Rate limit reached (HTTP 429)", message)
        case .serverError(let statusCode, let message):
            return Self.describe("DeepSeek server error (HTTP \(statusCode))", message)
        case .unexpectedStatus(let statusCode, let message):
            return Self.describe("Unexpected response (HTTP \(statusCode))", message)
        case .networkError(let underlying):
            return "Network error: \(underlying.localizedDescription)"
        case .invalidResponse(let detail):
            return "The response could not be decoded: \(detail)"
        case .emptyContent(let finishReason):
            if let finishReason {
                return "The response contained no reply text (finish reason: \(finishReason))."
            }
            return "The response contained no reply text."
        }
    }

    private static func describe(_ summary: String, _ message: String?) -> String {
        guard let message, !message.isEmpty else { return summary + "." }
        return "\(summary): \(message)"
    }
}
