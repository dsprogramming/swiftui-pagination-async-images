import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CharacterListViewModel")
@MainActor
struct CharacterListViewModelSearchTests {
    @Test("only the final name edit starts a request after a two-second debounce")
    func onlyFinalEditStartsRequestAfterDebounce() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        await service.stub(page: 1, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            matching: "Rick",
            with: .page(page(items: characters(startingAt: 100, count: 2), nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.updateSearchText("R")
        await sleeper.waitForAttempt(count: 1)
        viewModel.updateSearchText("Ri")
        await sleeper.waitForAttempt(count: 2)
        await sleeper.waitForCancellation(count: 1)
        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 3)
        await sleeper.waitForCancellation(count: 2)

        #expect(await service.requestedRequests.isEmpty)
        #expect(
            await sleeper.recordedDurations == [
                Duration.seconds(2),
                Duration.seconds(2),
                Duration.seconds(2)
            ]
        )

        #expect(await sleeper.resumeAttempt(at: 2))
        await service.waitForRequest(page: 1, matching: "Rick")

        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .all, name: "Rick")
            ]
        )

        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, matching: "Rick")
        await stateChange.wait()
    }

    @Test("a debounced query resets paging and replaces the feed with page 1")
    func queryResetsPagingAndReplacesFeed() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let firstItems = characters(count: 2)
        let laterItems = characters(startingAt: 3, count: 2)
        let searchItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstItems, nextPage: 4)))
        await service.stub(page: 4, with: .suspend)
        await service.stub(page: 4, with: .page(page(items: laterItems, nextPage: 5)))
        await service.stub(page: 1, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            matching: "Rick",
            with: .page(page(items: searchItems, nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        var stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 4)
        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 4)
        await stateChange.wait()
        #expect(viewModel.itemViewStates.map(\.id) == (firstItems + laterItems).map(\.id))

        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 1)
        #expect(await sleeper.resumeAttempt(at: 0))
        await service.waitForRequest(page: 1, matching: "Rick")

        #expect(viewModel.itemViewStates.isEmpty)
        #expect(isLoadingFirst(viewModel.state))

        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, matching: "Rick")
        await stateChange.wait()

        #expect(viewModel.itemViewStates.map(\.id) == searchItems.map(\.id))
        #expect(isLoaded(viewModel.state))
        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .all),
                CharacterRequest(page: 4, filter: .all),
                CharacterRequest(page: 1, filter: .all, name: "Rick")
            ]
        )
    }

    @Test("a superseded name request is cancelled and its stale response is discarded")
    func supersededQueryIsCancelledAndDiscarded() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let staleItems = characters(startingAt: 100, count: 2)
        let currentItems = characters(startingAt: 200, count: 2)
        await service.stub(page: 1, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            matching: "Rick",
            with: .page(page(items: staleItems, nextPage: 2))
        )
        await service.stub(page: 1, matching: "Morty", with: .suspend)
        await service.stub(
            page: 1,
            matching: "Morty",
            with: .page(page(items: currentItems, nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 1)
        #expect(await sleeper.resumeAttempt(at: 0))
        await service.waitForRequest(page: 1, matching: "Rick")

        viewModel.updateSearchText("Morty")
        await sleeper.waitForAttempt(count: 2)
        #expect(await sleeper.resumeAttempt(at: 1))
        await service.waitForRequest(page: 1, matching: "Morty")
        await service.waitForCancellation(page: 1, matching: "Rick")

        await service.release(page: 1, matching: "Rick")
        await service.waitForCompletion(page: 1, matching: "Rick")

        #expect(viewModel.itemViewStates.isEmpty)
        #expect(isLoadingFirst(viewModel.state))

        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, matching: "Morty")
        await stateChange.wait()

        #expect(viewModel.searchText == "Morty")
        #expect(viewModel.itemViewStates.map(\.id) == currentItems.map(\.id))
        #expect(isLoaded(viewModel.state))
        #expect(
            await service.recordedCancelledRequests == [
                CharacterRequest(page: 1, filter: .all, name: "Rick")
            ]
        )
    }

    @Test("a first-page 404 for a name query becomes no results")
    func firstPageNameNotFoundBecomesNoResults() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        await service.stub(page: 1, matching: "Nobody", with: .suspend)
        await service.stub(page: 1, matching: "Nobody", with: .failure(.unacceptableStatus(404)))
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.updateSearchText("Nobody")
        await sleeper.waitForAttempt(count: 1)
        #expect(await sleeper.resumeAttempt(at: 0))
        await service.waitForRequest(page: 1, matching: "Nobody")
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, matching: "Nobody")
        await stateChange.wait()

        #expect(viewModel.itemViewStates.isEmpty)
        #expect(isNoResults(viewModel.state))
    }

    @Test("a later-page 404 for a name query remains a recoverable error")
    func laterPageNameNotFoundRemainsError() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let searchItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            matching: "Rick",
            with: .page(page(items: searchItems, nextPage: 2))
        )
        await service.stub(page: 2, matching: "Rick", with: .suspend)
        await service.stub(page: 2, matching: "Rick", with: .failure(.unacceptableStatus(404)))
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 1)
        #expect(await sleeper.resumeAttempt(at: 0))
        await service.waitForRequest(page: 1, matching: "Rick")
        var stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, matching: "Rick")
        await stateChange.wait()

        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 2, matching: "Rick")
        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2, matching: "Rick")
        await stateChange.wait()

        #expect(viewModel.itemViewStates.map(\.id) == searchItems.map(\.id))
        #expect(isFailedNext(viewModel.state))
    }

    @Test("clearing search reloads the current status filter without a name")
    func clearingSearchRetainsStatusFilter() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let searchItems = characters(startingAt: 100, count: 2)
        let filteredItems = characters(startingAt: 200, count: 2)
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            with: .page(page(items: filteredItems, nextPage: 2))
        )
        await service.stub(page: 1, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            matching: "Rick",
            with: .page(page(items: searchItems, nextPage: 2))
        )
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            with: .page(page(items: filteredItems, nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)
        var stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await stateChange.wait()

        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 1)
        #expect(await sleeper.resumeAttempt(at: 0))
        await service.waitForRequest(page: 1, filteredBy: .dead, matching: "Rick")
        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead, matching: "Rick")
        await stateChange.wait()

        viewModel.updateSearchText("  \n ")
        await sleeper.waitForAttempt(count: 2)
        #expect(await sleeper.resumeAttempt(at: 1))
        await service.waitForRequest(page: 1, filteredBy: .dead, count: 2)
        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await stateChange.wait()

        #expect(viewModel.filter == .dead)
        #expect(viewModel.itemViewStates.map(\.id) == filteredItems.map(\.id))
        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .dead),
                CharacterRequest(page: 1, filter: .dead, name: "Rick"),
                CharacterRequest(page: 1, filter: .dead)
            ]
        )
    }

    @Test("a status change cancels pending debounce and immediately uses current text")
    func statusChangeCancelsDebounceAndUsesCurrentText() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        await service.stub(page: 1, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            matching: "Rick",
            with: .page(page(items: characters(count: 2), nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.updateSearchText("  Rick  ")
        await sleeper.waitForAttempt(count: 1)
        viewModel.selectFilter(.dead)

        await sleeper.waitForCancellation(count: 1)
        await service.waitForRequest(page: 1, filteredBy: .dead, matching: "Rick")
        #expect(viewModel.filter == .dead)
        #expect(viewModel.searchText == "  Rick  ")
        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .dead, name: "Rick")
            ]
        )

        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead, matching: "Rick")
        await stateChange.wait()
    }

    @Test("refresh cancels pending debounce and immediately uses current text")
    func refreshCancelsDebounceAndUsesCurrentText() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let initialItems = characters(count: 2)
        let refreshedItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, matching: "Morty", with: .suspend)
        await service.stub(
            page: 1,
            matching: "Morty",
            with: .page(page(items: refreshedItems, nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        var stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        viewModel.updateSearchText("Morty")
        await sleeper.waitForAttempt(count: 1)
        let refreshTask = Task { @MainActor in
            await viewModel.refresh()
        }

        await sleeper.waitForCancellation(count: 1)
        await service.waitForRequest(page: 1, matching: "Morty")
        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))
        #expect(isRefreshing(viewModel.state))

        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, matching: "Morty")
        await stateChange.wait()
        await refreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("retry preserves the active name and status query")
    func retryPreservesNameAndStatusQuery() async {
        let service = FakeCharacterService()
        let sleeper = TestSearchDebounceSleeper()
        let expectedItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            matching: "Rick",
            with: .failure(.unacceptableStatus(500))
        )
        await service.stub(page: 1, filteredBy: .dead, matching: "Rick", with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            matching: "Rick",
            with: .page(page(items: expectedItems, nextPage: 2))
        )
        let viewModel = makeViewModel(service: service, sleeper: sleeper)

        viewModel.updateSearchText("Rick")
        await sleeper.waitForAttempt(count: 1)
        viewModel.selectFilter(.dead)
        await sleeper.waitForCancellation(count: 1)
        await service.waitForRequest(page: 1, filteredBy: .dead, matching: "Rick")
        var stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead, matching: "Rick")
        await stateChange.wait()

        #expect(isFailedFirst(viewModel.state))

        viewModel.retry()
        await service.waitForRequest(
            page: 1,
            filteredBy: .dead,
            matching: "Rick",
            count: 2
        )
        stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead, matching: "Rick")
        await stateChange.wait()

        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .dead, name: "Rick"),
                CharacterRequest(page: 1, filter: .dead, name: "Rick")
            ]
        )
        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    private func makeViewModel(
        service: any CharacterService,
        sleeper: TestSearchDebounceSleeper
    ) -> CharacterListViewModel {
        CharacterListViewModel(
            service: service,
            layoutPreferenceStore: InMemoryLayoutPreferenceStore(),
            favoriteStore: InMemoryFavoriteStore(),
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

    private func isLoaded(_ state: CharacterListState) -> Bool {
        if case .loaded = state {
            return true
        }
        return false
    }

    private func isRefreshing(_ state: CharacterListState) -> Bool {
        if case .refreshing = state {
            return true
        }
        return false
    }

    private func isFailedFirst(_ state: CharacterListState) -> Bool {
        if case .failedFirst = state {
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

    private func isNoResults(_ state: CharacterListState) -> Bool {
        if case .noResults = state {
            return true
        }
        return false
    }

    @MainActor
    private final class InMemoryLayoutPreferenceStore: CharacterListLayoutPreferenceStore {
        func load() -> CharacterListLayout? {
            nil
        }

        func save(_ layout: CharacterListLayout) {}
    }

    @MainActor
    private final class InMemoryFavoriteStore: CharacterFavoriteStore {
        func load() -> Set<Int> {
            []
        }

        func save(_ favoriteCharacterIDs: Set<Int>) {}
    }
}
