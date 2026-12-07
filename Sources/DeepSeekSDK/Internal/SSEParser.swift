import Foundation

/// The meaning of one line of a chat completion event stream.
enum SSELine: Equatable {
    /// A `data:` line carrying a JSON payload.
    case data(String)
    /// The `data: [DONE]` terminator.
    case done
    /// A comment such as `: keep-alive`, a blank line, or an unused field.
    case ignored
}

/// Classifies lines of a Server-Sent Events stream.
///
/// The chat completions stream sends each JSON chunk on a single `data:`
/// line, so events are handled per line and multi-line `data:` fields are
/// not joined.
enum SSEParser {
    static func parse(_ line: String) -> SSELine {
        guard line.hasPrefix("data:") else { return .ignored }

        let payload = line.dropFirst("data:".count).trimmingCharacters(in: .whitespacesAndNewlines)
        if payload.isEmpty { return .ignored }
        if payload == "[DONE]" { return .done }
        return .data(payload)
    }
}
