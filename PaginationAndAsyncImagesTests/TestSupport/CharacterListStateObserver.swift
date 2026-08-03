import Observation
@testable import PaginationAndAsyncImages

@MainActor
final class CharacterListStateObserver {
    private var continuation: CheckedContinuation<Void, Never>?
    private var didObserveChange = false

    init(observing viewModel: CharacterListViewModel) {
        withObservationTracking {
            _ = viewModel.itemViewStates
            _ = viewModel.state
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.signalChange()
            }
        }
    }

    func wait() async {
        guard !didObserveChange else {
            return
        }

        await withCheckedContinuation { continuation in
            if didObserveChange {
                continuation.resume()
            } else {
                self.continuation = continuation
            }
        }
    }

    private func signalChange() {
        didObserveChange = true
        continuation?.resume()
        continuation = nil
    }
}
