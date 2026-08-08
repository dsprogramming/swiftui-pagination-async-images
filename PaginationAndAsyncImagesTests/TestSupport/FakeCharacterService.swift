import Foundation
@testable import PaginationAndAsyncImages

actor FakeCharacterService: CharacterService {
    enum Response: Sendable {
        case page(Page<Character>)
        case failure(APIError)
        case suspend
    }

    private var responses: [CharacterRequest: [Response]] = [:]
    private var requests: [CharacterRequest] = []
    private var requestWaiters: [CharacterRequest: [RequestWaiter]] = [:]
    private var cancelledRequests: [CharacterRequest] = []
    private var cancellationWaiters: [CharacterRequest: [RequestWaiter]] = [:]
    private var completedRequests: [CharacterRequest] = []
    private var completionWaiters: [CharacterRequest: [RequestWaiter]] = [:]
    private var continuations: [CharacterRequest: [CheckedContinuation<Result<Page<Character>, APIError>, Never>]] = [:]

    func stub(
        page: Int,
        filteredBy filter: CharacterStatusFilter = .all,
        matching name: String? = nil,
        with response: Response
    ) {
        let request = CharacterRequest(page: page, filter: filter, name: name)
        responses[request, default: []].append(response)
    }

    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter,
        matching name: String?
    ) async throws -> Page<Character> {
        let request = CharacterRequest(page: page, filter: filter, name: name)
        requests.append(request)
        resumeReadyWaiters(
            in: &requestWaiters,
            for: request,
            receivedCount: requests.count(where: { $0 == request })
        )
        defer {
            completedRequests.append(request)
            resumeReadyWaiters(
                in: &completionWaiters,
                for: request,
                receivedCount: completedRequests.count(where: { $0 == request })
            )
        }

        return try await withTaskCancellationHandler {
            let response = dequeueResponse(for: request)

            switch response {
            case let .page(result):
                return result
            case let .failure(error):
                throw error
            case .suspend:
                let result: Result<Page<Character>, APIError> = await withCheckedContinuation { continuation in
                    continuations[request, default: []].append(continuation)
                }
                return try result.get()
            }
        } onCancel: {
            Task {
                await self.recordCancellation(of: request)
            }
        }
    }

    var requestedPages: [Int] {
        requests.map(\.page)
    }

    var requestedRequests: [CharacterRequest] {
        requests
    }

    var recordedCancelledRequests: [CharacterRequest] {
        cancelledRequests
    }

    func waitForRequest(
        page: Int,
        filteredBy filter: CharacterStatusFilter = .all,
        matching name: String? = nil,
        count requestCount: Int = 1
    ) async {
        let request = CharacterRequest(page: page, filter: filter, name: name)
        if requests.count(where: { $0 == request }) >= requestCount {
            return
        }

        await withCheckedContinuation { continuation in
            requestWaiters[request, default: []].append(
                RequestWaiter(requestCount: requestCount, continuation: continuation)
            )
        }
    }

    func waitForCancellation(
        page: Int,
        filteredBy filter: CharacterStatusFilter = .all,
        matching name: String? = nil,
        count cancellationCount: Int = 1
    ) async {
        let request = CharacterRequest(page: page, filter: filter, name: name)
        if cancelledRequests.count(where: { $0 == request }) >= cancellationCount {
            return
        }

        await withCheckedContinuation { continuation in
            cancellationWaiters[request, default: []].append(
                RequestWaiter(requestCount: cancellationCount, continuation: continuation)
            )
        }
    }

    func waitForCompletion(
        page: Int,
        filteredBy filter: CharacterStatusFilter = .all,
        matching name: String? = nil,
        count completionCount: Int = 1
    ) async {
        let request = CharacterRequest(page: page, filter: filter, name: name)
        if completedRequests.count(where: { $0 == request }) >= completionCount {
            return
        }

        await withCheckedContinuation { continuation in
            completionWaiters[request, default: []].append(
                RequestWaiter(requestCount: completionCount, continuation: continuation)
            )
        }
    }

    func release(
        page: Int,
        filteredBy filter: CharacterStatusFilter = .all,
        matching name: String? = nil
    ) {
        let request = CharacterRequest(page: page, filter: filter, name: name)
        guard var requestContinuations = continuations[request], !requestContinuations.isEmpty else {
            return
        }

        let continuation = requestContinuations.removeFirst()
        continuations[request] = requestContinuations

        switch dequeueResponse(for: request) {
        case let .page(result):
            continuation.resume(returning: .success(result))
        case let .failure(error):
            continuation.resume(returning: .failure(error))
        case .suspend:
            continuation.resume(returning: .failure(.transport(URLError(.resourceUnavailable))))
        }
    }

    private func dequeueResponse(for request: CharacterRequest) -> Response {
        guard var requestResponses = responses[request], !requestResponses.isEmpty else {
            return .failure(.transport(URLError(.resourceUnavailable)))
        }

        let response = requestResponses.removeFirst()
        responses[request] = requestResponses
        return response
    }

    private func recordCancellation(of request: CharacterRequest) {
        cancelledRequests.append(request)
        resumeReadyWaiters(
            in: &cancellationWaiters,
            for: request,
            receivedCount: cancelledRequests.count(where: { $0 == request })
        )
    }

    private func resumeReadyWaiters(
        in waitersByRequest: inout [CharacterRequest: [RequestWaiter]],
        for request: CharacterRequest,
        receivedCount: Int
    ) {
        let waiters = waitersByRequest[request] ?? []
        let readyWaiters = waiters.filter { $0.requestCount <= receivedCount }
        waitersByRequest[request] = waiters.filter { $0.requestCount > receivedCount }
        for waiter in readyWaiters {
            waiter.continuation.resume()
        }
    }

    private struct RequestWaiter {
        let requestCount: Int
        let continuation: CheckedContinuation<Void, Never>
    }
}
