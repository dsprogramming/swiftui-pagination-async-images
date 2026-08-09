import Observation
import OSLog

@MainActor
@Observable
final class CharacterListViewModel {
    /// Number of rows from the end that enter the next-page trigger window; zero means
    /// only the last row. Keeping the policy here makes a distance change one edit.
    static let prefetchDistance = 0

    private static let searchDebounceDuration: Duration = .seconds(2)
    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "pagination"
    )

    private var items: [Character] = []
    private(set) var state: CharacterListState = .loadingFirst
    private(set) var layout: CharacterListLayout = .list
    private(set) var filter: CharacterStatusFilter = .all
    private(set) var searchText = ""

    private var nextPage: Int? = 1
    /// Identifies the current load so completions from cancelled, superseded tasks cannot mutate UI state.
    private var generation = 0
    private var loadTask: Task<Void, Never>?
    private var searchDebounceTask: Task<Void, Never>?
    private var appliedSearchTerm: String?
    private let service: any CharacterService
    private let layoutPreferenceStore: any CharacterListLayoutPreferenceStore
    private let favoriteStore: any CharacterFavoriteStore
    private let prefetchDistance: Int
    /// Suspends name edits without coupling deterministic tests to wall-clock time.
    private let searchDebounceSleep: @Sendable (Duration) async throws -> Void
    private let viewStateFactory = CharacterListViewStateFactory()
    private var favoriteCharacterIDs: Set<Int>

    var itemViewStates: [CharacterListItemViewState] {
        viewStateFactory.makeItemViewStates(
            from: items,
            favoriteCharacterIDs: favoriteCharacterIDs
        )
    }

    var layoutToolbarSymbolName: String {
        switch layout {
        case .list:
            "list.bullet"
        case .grid:
            "square.grid.2x2"
        }
    }

    init(
        service: any CharacterService,
        layoutPreferenceStore: any CharacterListLayoutPreferenceStore,
        favoriteStore: any CharacterFavoriteStore,
        prefetchDistance: Int = CharacterListViewModel.prefetchDistance,
        searchDebounceSleep: @escaping @Sendable (Duration) async throws -> Void = { duration in
            try await Task.sleep(for: duration)
        }
    ) {
        self.service = service
        self.layoutPreferenceStore = layoutPreferenceStore
        self.favoriteStore = favoriteStore
        self.prefetchDistance = max(0, prefetchDistance)
        self.searchDebounceSleep = searchDebounceSleep
        layout = layoutPreferenceStore.load() ?? .list
        favoriteCharacterIDs = favoriteStore.load()
    }

    func loadFirstPage() {
        guard case .loadingFirst = state, loadTask == nil else {
            return
        }

        load(page: 1, replacingAll: true, isRefresh: false, priority: .userInitiated)
    }

    func loadNextPageIfNeeded() {
        guard case .loaded = state, let page = nextPage else {
            return
        }

        load(page: page, replacingAll: false, isRefresh: false, priority: .utility)
    }

    func retry() {
        switch state {
        case .failedFirst:
            guard let page = nextPage else {
                return
            }
            load(page: page, replacingAll: true, isRefresh: false, priority: .userInitiated)
        case .failedNext:
            guard let page = nextPage else {
                return
            }
            load(page: page, replacingAll: false, isRefresh: false, priority: .utility)
        case .loadingFirst, .loaded, .loadingNext, .refreshing, .noResults, .endOfFeed:
            break
        }
    }

    /// Replaces the feed while retaining existing rows until the refreshed first page completes.
    func refresh() async {
        searchDebounceTask?.cancel()
        appliedSearchTerm = searchTerm
        loadTask?.cancel()
        generation += 1
        load(page: 1, replacingAll: true, isRefresh: true, priority: .userInitiated)
        await loadTask?.value
    }

    func selectLayout(_ layout: CharacterListLayout) {
        guard self.layout != layout else {
            return
        }

        self.layout = layout
        layoutPreferenceStore.save(layout)
    }

    func isFavorite(characterID: Int) -> Bool {
        favoriteCharacterIDs.contains(characterID)
    }

    func toggleFavorite(characterID: Int) {
        if favoriteCharacterIDs.contains(characterID) {
            favoriteCharacterIDs.remove(characterID)
        } else {
            favoriteCharacterIDs.insert(characterID)
        }
        favoriteStore.save(favoriteCharacterIDs)
    }

    func itemDidAppear(_ item: CharacterListItemViewState) {
        guard
            let appearedIndex = items.firstIndex(where: { $0.id == item.id }),
            !items.isEmpty
        else {
            return
        }

        let triggerIndex = max(0, items.count - prefetchDistance - 1)
        guard appearedIndex >= triggerIndex else {
            return
        }

        loadNextPageIfNeeded()
    }

    func selectFilter(_ filter: CharacterStatusFilter) {
        guard filter != self.filter else {
            return
        }

        searchDebounceTask?.cancel()
        self.filter = filter
        resetAndLoadFirstPage()
    }

    func updateSearchText(_ searchText: String) {
        guard searchText != self.searchText else {
            return
        }

        self.searchText = searchText
        searchDebounceTask?.cancel()
        let pendingSearchText = searchText
        let searchDebounceSleep = searchDebounceSleep

        searchDebounceTask = Task { [weak self, pendingSearchText, searchDebounceSleep] in
            do {
                try await searchDebounceSleep(Self.searchDebounceDuration)
            } catch is CancellationError {
                return
            } catch {
                return
            }

            guard !Task.isCancelled,
                  let self,
                  self.searchText == pendingSearchText else {
                return
            }

            self.resetAndLoadFirstPage()
        }
    }

    private func load(
        page: Int,
        replacingAll: Bool,
        isRefresh: Bool,
        priority: TaskPriority
    ) {
        if isRefresh {
            state = .refreshing
        } else {
            state = replacingAll ? .loadingFirst : .loadingNext
        }
        let loadGeneration = generation
        let requestFilter = filter
        let requestSearchTerm = appliedSearchTerm

        loadTask = Task(priority: priority) { [service, requestFilter, requestSearchTerm] in
            defer {
                if loadGeneration == self.generation {
                    self.loadTask = nil
                }
            }

            do {
                let page = try await service.characters(
                    page: page,
                    filteredBy: requestFilter,
                    matching: requestSearchTerm
                )
                guard loadGeneration == self.generation else {
                    return
                }
                apply(page, replacingAll: replacingAll)
            } catch is CancellationError {
                return
            } catch let error as APIError {
                guard loadGeneration == self.generation else {
                    return
                }

                if page == 1,
                   requestFilter != .all || requestSearchTerm != nil,
                   case .unacceptableStatus(404) = error {
                    state = .noResults
                    return
                }

                Self.logger.error("Character page request failed.")
                state = items.isEmpty ? .failedFirst(error) : .failedNext(error)
            } catch {
                return
            }
        }
    }

    private func apply(_ page: Page<Character>, replacingAll: Bool) {
        if replacingAll {
            items = page.items
        } else {
            items.append(contentsOf: page.items)
        }

        nextPage = page.nextPage
        state = page.nextPage == nil ? .endOfFeed : .loaded
    }

    private var searchTerm: String? {
        let trimmedSearchText = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedSearchText.isEmpty ? nil : trimmedSearchText
    }

    private func resetAndLoadFirstPage() {
        loadTask?.cancel()
        generation += 1
        appliedSearchTerm = searchTerm
        items = []
        nextPage = 1
        load(page: 1, replacingAll: true, isRefresh: false, priority: .userInitiated)
    }
}
