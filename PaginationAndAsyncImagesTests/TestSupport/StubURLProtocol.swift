import Foundation

final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    enum Response: Sendable {
        case http(statusCode: Int, headers: [String: String] = [:], body: Data)
        case failure(URLError)
    }

    enum Delivery: Sendable {
        case immediate(Response)
        case gated(Response)
    }

    private static let store = StubURLProtocolStore()

    static func reset() async {
        store.reset()
    }

    static func stub(_ delivery: Delivery, for url: URL) async {
        store.stub(delivery, for: url)
    }

    static func requestCount(for url: URL) async -> Int {
        store.requestCount(for: url)
    }

    static func stopLoadingCount(for url: URL) async -> Int {
        store.stopLoadingCount(for: url)
    }

    static func waitForRequest(for url: URL) async {
        await store.waitForRequestCount(1, for: url)
    }

    static func waitForRequestCount(_ count: Int, for url: URL) async {
        await store.waitForRequestCount(count, for: url)
    }

    static func waitForStopLoadingCount(_ count: Int, for url: URL) async {
        await store.waitForStopLoadingCount(count, for: url)
    }

    static func releaseResponse(for url: URL) async {
        store.releaseResponse(for: url)
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Self.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url != nil
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.badURL)
            )
            return
        }

        Self.store.start(self, for: url)
    }

    override func stopLoading() {
        guard let url = request.url else {
            return
        }

        Self.store.stop(self, for: url)
    }

    fileprivate func deliver(_ response: Response) {
        switch response {
        case let .http(statusCode, headers, body):
            guard let url = request.url else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }

            guard let httpResponse = HTTPURLResponse(
                url: url,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: headers
            ) else {
                client?.urlProtocol(
                    self,
                    didFailWithError: URLError(.badServerResponse)
                )
                return
            }

            client?.urlProtocol(
                self,
                didReceive: httpResponse,
                cacheStoragePolicy: .notAllowed
            )
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)

        case let .failure(error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

private final class StubURLProtocolStore: @unchecked Sendable {
    private struct CountWaiter {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private struct Route {
        var delivery: StubURLProtocol.Delivery
        var waitingProtocols: [ObjectIdentifier: StubURLProtocol] = [:]
        var requestWaiters: [CountWaiter] = []
        var stopLoadingWaiters: [CountWaiter] = []
        var requestCount = 0
        var stoppedProtocolIDs: Set<ObjectIdentifier> = []
    }

    private var routes: [URL: Route] = [:]
    private let lock = NSLock()

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        routes.removeAll()
    }

    func stub(_ delivery: StubURLProtocol.Delivery, for url: URL) {
        lock.lock()
        defer { lock.unlock() }
        routes[url] = Route(delivery: delivery)
    }

    func requestCount(for url: URL) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return routes[url]?.requestCount ?? 0
    }

    func stopLoadingCount(for url: URL) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return routes[url]?.stoppedProtocolIDs.count ?? 0
    }

    func waitForRequestCount(_ count: Int, for url: URL) async {
        await withCheckedContinuation { continuation in
            lock.lock()
            defer { lock.unlock() }

            if routes[url]?.requestCount ?? 0 >= count {
                continuation.resume()
                return
            }

            guard var route = routes[url] else {
                continuation.resume()
                return
            }

            route.requestWaiters.append(
                CountWaiter(count: count, continuation: continuation)
            )
            routes[url] = route
        }
    }

    func waitForStopLoadingCount(_ count: Int, for url: URL) async {
        await withCheckedContinuation { continuation in
            lock.lock()
            defer { lock.unlock() }

            if routes[url]?.stoppedProtocolIDs.count ?? 0 >= count {
                continuation.resume()
                return
            }

            guard var route = routes[url] else {
                continuation.resume()
                return
            }

            route.stopLoadingWaiters.append(
                CountWaiter(count: count, continuation: continuation)
            )
            routes[url] = route
        }
    }

    func start(_ protocolInstance: StubURLProtocol, for url: URL) {
        let response: StubURLProtocol.Response?
        let requestWaiters: [CheckedContinuation<Void, Never>]

        lock.lock()
        guard var route = routes[url] else {
            lock.unlock()
            protocolInstance.deliver(.failure(URLError(.resourceUnavailable)))
            return
        }

        route.requestCount += 1
        requestWaiters = route.requestWaiters
            .filter { $0.count <= route.requestCount }
            .map(\.continuation)
        route.requestWaiters.removeAll { $0.count <= route.requestCount }

        switch route.delivery {
        case let .immediate(configuredResponse):
            routes[url] = route
            response = configuredResponse

        case .gated:
            route.waitingProtocols[ObjectIdentifier(protocolInstance)] = protocolInstance
            routes[url] = route
            response = nil
        }

        lock.unlock()

        for waiter in requestWaiters {
            waiter.resume()
        }

        if let response {
            protocolInstance.deliver(response)
        }
    }

    func releaseResponse(for url: URL) {
        lock.lock()
        guard var route = routes[url] else {
            lock.unlock()
            return
        }

        guard case let .gated(response) = route.delivery else {
            lock.unlock()
            return
        }

        let waitingProtocols = route.waitingProtocols.values
        route.waitingProtocols.removeAll()
        route.delivery = .immediate(response)
        routes[url] = route
        lock.unlock()

        for protocolInstance in waitingProtocols {
            protocolInstance.deliver(response)
        }
    }

    func stop(_ protocolInstance: StubURLProtocol, for url: URL) {
        let stopLoadingWaiters: [CheckedContinuation<Void, Never>]

        lock.lock()
        guard var route = routes[url] else {
            lock.unlock()
            return
        }

        let identifier = ObjectIdentifier(protocolInstance)
        guard route.waitingProtocols.removeValue(forKey: identifier) != nil else {
            lock.unlock()
            return
        }

        route.stoppedProtocolIDs.insert(identifier)
        stopLoadingWaiters = route.stopLoadingWaiters
            .filter { $0.count <= route.stoppedProtocolIDs.count }
            .map(\.continuation)
        route.stopLoadingWaiters.removeAll {
            $0.count <= route.stoppedProtocolIDs.count
        }
        routes[url] = route
        lock.unlock()

        for waiter in stopLoadingWaiters {
            waiter.resume()
        }
    }
}
