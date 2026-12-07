import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import DeepSeekSDK

/// A transport that records every request and answers from a closure.
final class MockTransport: HTTPTransport, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, HTTPURLResponse)

    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let handler: Handler
    private let streamFailure: (any Error)?

    /// - Parameters:
    ///   - streamFailure: An error thrown by `stream(_:)` after it has
    ///     delivered every line of the body, to simulate a dropped connection.
    ///   - handler: Produces the response for each request.
    init(streamFailure: (any Error)? = nil, handler: @escaping Handler) {
        self.streamFailure = streamFailure
        self.handler = handler
    }

    var requests: [URLRequest] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        record(request)
        return try handler(request)
    }

    /// Delivers the handler's body one line at a time, dropping blank lines
    /// the way `URLSession.AsyncBytes.lines` does.
    func stream(_ request: URLRequest) -> AsyncThrowingStream<HTTPStreamEvent, Error> {
        record(request)
        return AsyncThrowingStream<HTTPStreamEvent, Error> { continuation in
            do {
                let (data, response) = try handler(request)
                continuation.yield(.response(response))
                for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
                    continuation.yield(.line(String(line)))
                }
                continuation.finish(throwing: streamFailure)
            } catch {
                continuation.finish(throwing: error)
            }
        }
    }

    private func record(_ request: URLRequest) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(request)
    }
}

func httpResponse(status: Int, body: String) -> (Data, HTTPURLResponse) {
    let response = HTTPURLResponse(
        url: URL(string: "https://api.deepseek.com/chat/completions")!,
        statusCode: status,
        httpVersion: "HTTP/1.1",
        headerFields: ["Content-Type": "application/json"]
    )!
    return (Data(body.utf8), response)
}
