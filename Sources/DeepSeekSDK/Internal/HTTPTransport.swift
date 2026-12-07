import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// What a streaming request produces: the response head, then body lines.
enum HTTPStreamEvent: Sendable {
    case response(HTTPURLResponse)
    case line(String)
}

/// Sends HTTP requests and returns the raw response.
///
/// The client depends on this instead of `URLSession` so tests can supply
/// canned responses without touching the network.
protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)

    /// Starts a request and delivers its body line by line as it arrives.
    ///
    /// The stream yields exactly one `.response` event before any `.line`.
    /// Blank lines may be omitted. Ending iteration cancels the request.
    func stream(_ request: URLRequest) -> AsyncThrowingStream<HTTPStreamEvent, Error>
}

struct URLSessionTransport: HTTPTransport {
    let session: URLSession

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, httpResponse)
    }

    func stream(_ request: URLRequest) -> AsyncThrowingStream<HTTPStreamEvent, Error> {
        let session = self.session
        return AsyncThrowingStream<HTTPStreamEvent, Error> { continuation in
            let task = Task {
                do {
                    #if canImport(FoundationNetworking)
                    // swift-corelibs-foundation has no incremental byte API,
                    // so the body is delivered once the response completes.
                    let (data, response) = try await session.data(for: request)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw URLError(.badServerResponse)
                    }
                    continuation.yield(.response(httpResponse))
                    for line in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
                        continuation.yield(.line(String(line)))
                    }
                    #else
                    let (bytes, response) = try await session.bytes(for: request)
                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw URLError(.badServerResponse)
                    }
                    continuation.yield(.response(httpResponse))
                    for try await line in bytes.lines {
                        continuation.yield(.line(line))
                    }
                    #endif
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
