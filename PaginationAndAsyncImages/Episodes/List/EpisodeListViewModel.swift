import Observation
import OSLog

@MainActor
@Observable
final class EpisodeListViewModel {
    /// Identifies the requested operation without permitting contradictory Boolean combinations.
    private enum LoadKind: Equatable {
        case first
        case next
        case refresh

        var replacesAll: Bool {
            self != .next
        }

        var priority: TaskPriority {
            self == .next ? .utility : .userInitiated
        }
    }

    /// Tracks the operation lifecycle; `state` projects it into view-specific presentation.
    private enum Phase {
        case initial
        case idle
        case loading(LoadKind)
        case failed(APIError, LoadKind)
    }

    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "episode-pagination"
    )

    private(set) var itemViewStates: [EpisodeListItemViewState] = []

    private var phase: Phase = .initial
    private var nextPage: Int? = 1
    /// Identifies the active operation so superseded completions cannot mutate presentation state.
    private var generation = 0
    private var loadTask: Task<Void, Never>?
    private let service: EpisodeService

    var state: EpisodeListState {
        switch phase {
        case .initial, .loading(.first):
            .loadingFirst
        case .loading(.next):
            .loadingNext
        case .loading(.refresh):
            .refreshing
        case let .failed(error, kind):
            kind == .first || itemViewStates.isEmpty ? .failedFirst(error) : .failedNext(error)
        case .idle:
            nextPage == nil ? .endOfFeed : .loaded
        }
    }

    init(service: EpisodeService) {
        self.service = service
    }

    func loadFirstPage() {
        guard case .initial = phase else {
            return
        }

        load(.first)
    }

    func loadNextPageIfNeeded() {
        guard case .idle = phase, nextPage != nil else {
            return
        }

        load(.next)
    }

    func retry() {
        guard case let .failed(_, kind) = phase else {
            return
        }

        load(kind)
    }

    func refresh() async {
        load(.refresh)
        let refreshTask = loadTask
        await refreshTask?.value
    }

    func itemDidAppear(_ item: EpisodeListItemViewState) {
        guard item.id == itemViewStates.last?.id else {
            return
        }

        loadNextPageIfNeeded()
    }

    private func load(_ kind: LoadKind) {
        let page: Int
        switch kind {
        case .first, .refresh:
            page = 1
        case .next:
            guard let nextPage else {
                return
            }
            page = nextPage
        }

        loadTask?.cancel()
        generation += 1
        phase = .loading(kind)

        let loadGeneration = generation
        loadTask = Task(priority: kind.priority) { [service] in
            defer {
                if loadGeneration == self.generation {
                    self.loadTask = nil
                }
            }

            do {
                let result = try await service.episodes(page: page)
                guard loadGeneration == self.generation else {
                    return
                }

                apply(result, kind: kind)
            } catch is CancellationError {
                return
            } catch let error as APIError {
                guard loadGeneration == self.generation else {
                    return
                }

                Self.logger.error("Episode page request failed.")
                phase = .failed(error, kind)
            } catch {
                return
            }
        }
    }

    private func apply(_ page: Page<Episode>, kind: LoadKind) {
        let newItems = page.items.map(EpisodeListItemViewState.init)
        if kind.replacesAll {
            itemViewStates = newItems
        } else {
            itemViewStates.append(contentsOf: newItems)
        }

        nextPage = page.nextPage
        phase = .idle
    }
}
