import Observation

@MainActor
@Observable
final class CharacterListViewModel {
    private(set) var items: [Character] = []
    private(set) var state: CharacterListState = .loadingFirst

    private var nextPage: Int? = 1
    private let service: CharacterService

    init(service: CharacterService) {
        self.service = service
    }

    func loadFirstPage() {
        guard case .loadingFirst = state else {
            return
        }

        load(page: 1, replacingAll: true, priority: .userInitiated)
    }

    func loadNextPageIfNeeded() {
        guard case .loaded = state, let page = nextPage else {
            return
        }

        load(page: page, replacingAll: false, priority: .utility)
    }

    private func load(page: Int, replacingAll: Bool, priority: TaskPriority) {
        state = replacingAll ? .loadingFirst : .loadingNext

        Task(priority: priority) { [service] in
            do {
                let page = try await service.characters(page: page)
                apply(page, replacingAll: replacingAll)
            } catch {
                // Failure-state transitions are introduced with retry behaviour in step 6.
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
}
