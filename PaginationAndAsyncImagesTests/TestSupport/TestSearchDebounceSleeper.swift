import Foundation

actor TestSearchDebounceSleeper {
    private struct Attempt: Sendable {
        let identifier: Int
        let duration: Duration
    }

    private struct CountWaiter {
        let count: Int
        let continuation: CheckedContinuation<Void, Never>
    }

    private var nextIdentifier = 0
    private var attempts: [Attempt] = []
    private var continuations: [Int: CheckedContinuation<Void, any Error>] = [:]
    private var attemptWaiters: [CountWaiter] = []
    private var cancelledAttemptCount = 0
    private var cancellationWaiters: [CountWaiter] = []

    func sleep(for duration: Duration) async throws {
        let identifier = nextIdentifier
        nextIdentifier += 1

        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { continuation in
                attempts.append(Attempt(identifier: identifier, duration: duration))
                continuations[identifier] = continuation
                resumeReadyWaiters(in: &attemptWaiters, receivedCount: attempts.count)
            }
        } onCancel: {
            Task {
                await self.cancelAttempt(identifier)
            }
        }
    }

    var recordedDurations: [Duration] {
        attempts.map(\.duration)
    }

    func waitForAttempt(count: Int) async {
        guard attempts.count < count else {
            return
        }

        await withCheckedContinuation { continuation in
            attemptWaiters.append(CountWaiter(count: count, continuation: continuation))
        }
    }

    func waitForCancellation(count: Int) async {
        guard cancelledAttemptCount < count else {
            return
        }

        await withCheckedContinuation { continuation in
            cancellationWaiters.append(CountWaiter(count: count, continuation: continuation))
        }
    }

    @discardableResult
    func resumeAttempt(at index: Int) -> Bool {
        guard attempts.indices.contains(index) else {
            return false
        }

        let identifier = attempts[index].identifier
        guard let continuation = continuations.removeValue(forKey: identifier) else {
            return false
        }

        continuation.resume()
        return true
    }

    private func cancelAttempt(_ identifier: Int) {
        guard let continuation = continuations.removeValue(forKey: identifier) else {
            return
        }

        cancelledAttemptCount += 1
        continuation.resume(throwing: CancellationError())
        resumeReadyWaiters(
            in: &cancellationWaiters,
            receivedCount: cancelledAttemptCount
        )
    }

    private func resumeReadyWaiters(
        in waiters: inout [CountWaiter],
        receivedCount: Int
    ) {
        let readyWaiters = waiters.filter { $0.count <= receivedCount }
        waiters.removeAll { $0.count <= receivedCount }
        for waiter in readyWaiters {
            waiter.continuation.resume()
        }
    }
}
