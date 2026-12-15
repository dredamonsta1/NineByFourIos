import Foundation

/// Stands in for the server in tests.
///
/// APIClient sends everything through URLSession.shared, so registering this
/// protocol intercepts every request without changing app code. Any request
/// without a stub fails instead of reaching the real API: tests must never
/// talk to production.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    struct Stub {
        let status: Int
        let body: Data
        var contentType = "application/json"
        /// Seconds to hold the reply, to test a slow answer losing a race.
        var delay: TimeInterval = 0
    }

    nonisolated(unsafe) private static var stubs: [String: Stub] = [:]
    nonisolated(unsafe) private(set) static var requests: [URLRequest] = []
    private static let lock = NSLock()

    /// Key is "METHOD /path", e.g. "POST /profile/list/85".
    static func stub(_ method: String, _ path: String, status: Int = 200, body: String = "{}", delay: TimeInterval = 0) {
        lock.withLock { stubs["\(method) /api\(path)"] = Stub(status: status, body: Data(body.utf8), delay: delay) }
    }

    /// Raw bytes, e.g. an audio file for the player to download. The URL's
    /// path must start with /api like every other stub.
    static func stub(_ method: String, _ path: String, data: Data, contentType: String, delay: TimeInterval = 0) {
        lock.withLock {
            stubs["\(method) /api\(path)"] = Stub(status: 200, body: data, contentType: contentType, delay: delay)
        }
    }

    static func reset() {
        lock.withLock {
            stubs = [:]
            requests = []
        }
    }

    /// "METHOD /path" for every request made, in order, without the /api prefix.
    static var calls: [String] {
        lock.withLock {
            requests.map { "\($0.httpMethod ?? "GET") \($0.url?.path.replacingOccurrences(of: "/api", with: "", options: .anchored) ?? "")" }
        }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let key = "\(request.httpMethod ?? "GET") \(request.url?.path ?? "")"
        let stub = Self.lock.withLock { () -> Stub? in
            Self.requests.append(request)
            return Self.stubs[key]
        }
        guard let stub, let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: stub.status, httpVersion: nil, headerFields: ["Content-Type": stub.contentType])
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        let deliver = { [self] in
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: stub.body)
            client?.urlProtocolDidFinishLoading(self)
        }
        if stub.delay > 0 {
            DispatchQueue.global().asyncAfter(deadline: .now() + stub.delay, execute: deliver)
        } else {
            deliver()
        }
    }

    override func stopLoading() {}
}
