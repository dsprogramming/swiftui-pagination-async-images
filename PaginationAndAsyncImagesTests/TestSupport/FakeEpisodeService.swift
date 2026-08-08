import Foundation
@testable import PaginationAndAsyncImages

actor FakeEpisodeService: EpisodeService {
    enum Response: Sendable {
        case page(Page<Episode>)
        case failure(APIError)
        case suspend
    }

    private var responses: [Int: [Response]] = [:]
    private var requests: [Int] = []
    private var requestWaiters: [Int: [RequestWaiter]] = [:]
    private var continuations: [Int: [CheckedContinuation<Result<Page<Episode>, APIError>, Never>]] = [:]

    func stub(page: Int, with response: Response) {
        responses[page, default: []].append(response)
    }

    func episodes(page: Int) async throws -> Page<Episode> {
        requests.append(page)
        resumeRequestWaiters(for: page)

        switch dequeueResponse(for: page) {
        case let .page(result):
            return result
        case let .failure(error):
            throw error
        case .suspend:
            let result: Result<Page<Episode>, APIError> = await withCheckedContinuation { continuation in
                continuations[page, default: []].append(continuation)
            }
            return try result.get()
        }
    }

    var requestedPages: [Int] {
        requests
    }

    func waitForRequest(page: Int, count requestCount: Int = 1) async {
        if requests.count(where: { $0 == page }) >= requestCount {
            return
        }

        await withCheckedContinuation { continuation in
            requestWaiters[page, default: []].append(
                RequestWaiter(requestCount: requestCount, continuation: continuation)
            )
        }
    }

    func release(page: Int) {
        guard var pageContinuations = continuations[page], !pageContinuations.isEmpty else {
            return
        }

        let continuation = pageContinuations.removeFirst()
        continuations[page] = pageContinuations

        switch dequeueResponse(for: page) {
        case let .page(result):
            continuation.resume(returning: .success(result))
        case let .failure(error):
            continuation.resume(returning: .failure(error))
        case .suspend:
            continuation.resume(returning: .failure(.transport(URLError(.resourceUnavailable))))
        }
    }

    private func resumeRequestWaiters(for page: Int) {
        let receivedRequestCount = requests.count(where: { $0 == page })
        let waiters = requestWaiters[page] ?? []
        let readyWaiters = waiters.filter { $0.requestCount <= receivedRequestCount }
        requestWaiters[page] = waiters.filter { $0.requestCount > receivedRequestCount }
        readyWaiters.forEach { $0.continuation.resume() }
    }

    private func dequeueResponse(for page: Int) -> Response {
        guard var pageResponses = responses[page], !pageResponses.isEmpty else {
            return .failure(.transport(URLError(.resourceUnavailable)))
        }

        let response = pageResponses.removeFirst()
        responses[page] = pageResponses
        return response
    }

    private struct RequestWaiter {
        let requestCount: Int
        let continuation: CheckedContinuation<Void, Never>
    }
}
