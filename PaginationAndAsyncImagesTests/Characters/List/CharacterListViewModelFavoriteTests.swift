import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CharacterListViewModel favorites")
@MainActor
struct CharacterListViewModelFavoriteTests {
    @Test("saved favorites are restored before the first page completes")
    func favoritesRestoreBeforeFirstPageCompletes() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(
            page: 1,
            with: .page(page(items: characters(count: 1), nextPage: nil))
        )
        let favoriteStore = RecordingFavoriteStore(initialIdentifiers: [1])
        let viewModel = makeViewModel(service: service, favoriteStore: favoriteStore)

        #expect(viewModel.isFavorite(characterID: 1))
        #expect(await service.requestedRequests.isEmpty)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)

        #expect(viewModel.isFavorite(characterID: 1))
        #expect(isLoadingFirst(viewModel.state))
        #expect(viewModel.itemViewStates.isEmpty)

        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(viewModel.itemViewStates.first?.isFavorite == true)
    }

    @Test("toggling identifiers adds and removes them and persists every result")
    func togglingPersistsEveryResultWithoutAServiceRequest() async {
        let service = FakeCharacterService()
        let favoriteStore = RecordingFavoriteStore()
        let viewModel = makeViewModel(service: service, favoriteStore: favoriteStore)

        viewModel.toggleFavorite(characterID: 7)
        viewModel.toggleFavorite(characterID: 11)
        viewModel.toggleFavorite(characterID: 7)

        #expect(!viewModel.isFavorite(characterID: 7))
        #expect(viewModel.isFavorite(characterID: 11))
        #expect(favoriteStore.savedIdentifierSets == [[7], [7, 11], [11]])
        #expect(await service.requestedRequests.isEmpty)
    }

    @Test("list grid and detail derive immediate favorite state from one identifier set")
    func everyPresentationDerivesImmediateSharedState() async {
        let service = FakeCharacterService()
        let expectedItems = characters(count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(
            page: 1,
            with: .page(page(items: expectedItems, nextPage: 2))
        )
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(viewModel.itemViewStates.first?.isFavorite == false)

        viewModel.toggleFavorite(characterID: 1)

        #expect(viewModel.itemViewStates.first?.isFavorite == true)
        #expect(viewModel.isFavorite(characterID: 1))

        viewModel.selectLayout(.grid)

        #expect(viewModel.itemViewStates.first?.isFavorite == true)

        viewModel.toggleFavorite(characterID: 1)

        #expect(viewModel.itemViewStates.first?.isFavorite == false)
        #expect(!viewModel.isFavorite(characterID: 1))
        #expect(await service.requestedRequests == [CharacterRequest(page: 1, filter: .all)])
    }

    @Test("favorite toggles preserve paging layout query failure and retry state")
    func favoriteTogglePreservesCharacterFeatureState() async throws {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let expectedItems = characters(count: 2)
        await service.stub(page: 1, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            matching: "Rick",
            with: .page(page(items: expectedItems, nextPage: 2))
        )
        await service.stub(page: 2, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 2,
            filteredBy: .dead,
            matching: "Rick",
            with: .failure(.unacceptableStatus(500))
        )
        await service.stub(page: 2, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 2,
            filteredBy: .dead,
            matching: "Rick",
            with: .page(page(items: [], nextPage: 3))
        )
        let favoriteStore = RecordingFavoriteStore()
        let viewModel = makeViewModel(
            service: service,
            favoriteStore: favoriteStore,
            sleeper: sleeper
        )

        viewModel.selectLayout(.grid)
        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 1)
        viewModel.selectFilter(.dead)
        await sleeper.waitForCancellation(count: 1)
        await service.waitForRequest(page: 1, filteredBy: .dead, matching: "Rick")
        var stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead, matching: "Rick")
        await stateChange.wait()

        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2, filteredBy: .dead, matching: "Rick")
        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2, filteredBy: .dead, matching: "Rick")
        await stateChange.wait()

        let requestsBeforeToggle = await service.requestedRequests
        viewModel.toggleFavorite(characterID: 1)

        #expect(viewModel.layout == .grid)
        #expect(viewModel.filter == .dead)
        #expect(viewModel.searchText == "Rick")
        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(viewModel.itemViewStates.first?.isFavorite == true)
        #expect(isFailedNext(viewModel.state))
        #expect(favoriteStore.savedIdentifierSets == [[1]])
        #expect(await service.requestedRequests == requestsBeforeToggle)

        viewModel.retry()
        await service.waitForRequest(
            page: 2,
            filteredBy: .dead,
            matching: "Rick",
            count: 2
        )

        #expect(
            await service.requestedRequests == requestsBeforeToggle + [
                CharacterRequest(page: 2, filter: .dead, name: "Rick")
            ]
        )

        await service.release(page: 2, filteredBy: .dead, matching: "Rick")
    }

    private func makeViewModel(
        service: any CharacterService,
        favoriteStore: RecordingFavoriteStore = RecordingFavoriteStore(),
        sleeper: TestSearchDebounceSleeper? = nil
    ) -> CharacterListViewModel {
        guard let sleeper else {
            return CharacterListViewModel(
                service: service,
                layoutPreferenceStore: InMemoryLayoutPreferenceStore(),
                favoriteStore: favoriteStore
            )
        }

        return CharacterListViewModel(
            service: service,
            layoutPreferenceStore: InMemoryLayoutPreferenceStore(),
            favoriteStore: favoriteStore,
            searchDebounceSleep: { duration in
                try await sleeper.sleep(for: duration)
            }
        )
    }

    private func page(items: [Character], nextPage: Int?) -> Page<Character> {
        Page(items: items, nextPage: nextPage, totalPages: nextPage == nil ? 1 : nextPage ?? 1)
    }

    private func characters(startingAt start: Int = 1, count: Int) -> [Character] {
        (start..<(start + count)).map { identifier in
            Character(
                id: identifier,
                name: "Character \(identifier)",
                status: .alive,
                species: "Human",
                gender: "Unknown",
                origin: Place(name: "Earth", url: ""),
                location: Place(name: "Earth", url: ""),
                imageURL: URL(filePath: "/avatars/\(identifier).jpg")
            )
        }
    }

    private func isLoadingFirst(_ state: CharacterListState) -> Bool {
        if case .loadingFirst = state {
            return true
        }
        return false
    }

    private func isFailedNext(_ state: CharacterListState) -> Bool {
        if case .failedNext = state {
            return true
        }
        return false
    }

    @MainActor
    private final class RecordingFavoriteStore: CharacterFavoriteStore {
        private let initialIdentifiers: Set<Int>
        private(set) var savedIdentifierSets: [Set<Int>] = []

        init(initialIdentifiers: Set<Int> = []) {
            self.initialIdentifiers = initialIdentifiers
        }

        func load() -> Set<Int> {
            initialIdentifiers
        }

        func save(_ favoriteCharacterIDs: Set<Int>) {
            savedIdentifierSets.append(favoriteCharacterIDs)
        }
    }

    @MainActor
    private final class InMemoryLayoutPreferenceStore: CharacterListLayoutPreferenceStore {
        func load() -> CharacterListLayout? {
            nil
        }

        func save(_ layout: CharacterListLayout) {}
    }
}
