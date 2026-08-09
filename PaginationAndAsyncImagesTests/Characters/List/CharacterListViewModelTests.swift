import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CharacterListViewModel")
@MainActor
struct CharacterListViewModelTests {
    @Test("the first load requests page 1")
    func firstLoadRequestsPageOne() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: [], nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()

        await service.waitForRequest(page: 1)
        #expect(await service.requestedPages == [1])

        await service.release(page: 1)
    }

    @Test("reappearing keeps the in-flight first page and does not start it twice")
    func repeatedFirstLoadKeepsOneRequest() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: [], nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)

        #expect(await service.requestedPages == [1])

        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(isLoaded(viewModel.state))
    }

    @Test("a successful first page with a cursor enters the loaded state")
    func successfulFirstPageEntersLoadedState() async {
        let service = FakeCharacterService()
        let expectedItems = characters(count: 20)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: expectedItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("a trigger after the first page requests and appends the next page")
    func triggerRequestsAndAppendsNextPage() async throws {
        let service = FakeCharacterService()
        let firstPageItems = characters(count: 3)
        let secondPageItems = characters(startingAt: 4, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstPageItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: secondPageItems, nextPage: 3)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await firstPageStateChange.wait()
        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2)
        let secondPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2)
        await secondPageStateChange.wait()

        #expect(await service.requestedPages == [1, 2])
        #expect(viewModel.itemViewStates.map(\.id) == (firstPageItems + secondPageItems).map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("an item before the last does not request the next page")
    func nonLastItemDoesNotRequestNextPage() async throws {
        let service = FakeCharacterService()
        let firstPageItems = characters(count: 3)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstPageItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        let firstItem = try #require(viewModel.itemViewStates.first)
        viewModel.itemDidAppear(firstItem)

        #expect(await service.requestedPages == [1])
    }

    @Test("the configured prefetch distance defines the trigger window")
    func configuredPrefetchDistanceDefinesTriggerWindow() async throws {
        let service = FakeCharacterService()
        let firstPageItems = characters(count: 6)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstPageItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: [], nextPage: 3)))
        let viewModel = makeViewModel(service: service, prefetchDistance: 2)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        viewModel.itemDidAppear(viewModel.itemViewStates[2])
        #expect(await service.requestedPages == [1])

        viewModel.itemDidAppear(viewModel.itemViewStates[3])
        await service.waitForRequest(page: 2)

        #expect(await service.requestedPages == [1, 2])

        await service.release(page: 2)
    }

    @Test("repeated triggers while a page is loading make one request")
    func repeatedTriggersWhileLoadingMakeOneRequest() async throws {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .page(page(items: characters(count: 2), nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: [], nextPage: 3)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await firstPageStateChange.wait()
        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        viewModel.itemDidAppear(lastItem)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2)

        #expect(await service.requestedPages == [1, 2])

        await service.release(page: 2)
    }

    @Test("a page without a cursor ends the feed and ignores later triggers")
    func pageWithoutCursorEndsTheFeed() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: characters(count: 3), nextPage: nil)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()
        viewModel.loadNextPageIfNeeded()

        #expect(isEndOfFeed(viewModel.state))
        #expect(await service.requestedPages == [1])
    }

    @Test("a first-page failure enters the full-screen failure state")
    func firstPageFailureEntersFailedFirstState() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .failure(.transport(URLError(.notConnectedToInternet))))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(viewModel.itemViewStates.isEmpty)
        #expect(isOfflineFirstPageFailure(viewModel.state))
    }

    @Test("a later-page failure preserves loaded items and ignores the trigger")
    func laterPageFailurePreservesItemsAndIgnoresTrigger() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 3)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .failure(.unacceptableStatus(500)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await firstPageStateChange.wait()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 2)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2)
        await failureStateChange.wait()
        viewModel.loadNextPageIfNeeded()

        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))
        #expect(isFailedNext(viewModel.state))
        #expect(await service.requestedPages == [1, 2])
    }

    @Test("retrying a first-page failure requests page 1 and returns to loading first")
    func retryFirstPageFailureRequestsFirstPage() async {
        let service = FakeCharacterService()
        let expectedItems = characters(count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .failure(.unacceptableStatus(500)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: expectedItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await failureStateChange.wait()
        viewModel.retry()
        await service.waitForRequest(page: 1, count: 2)

        #expect(isLoadingFirst(viewModel.state))

        let successStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await successStateChange.wait()

        #expect(await service.requestedPages == [1, 1])
        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("retrying a later-page failure requests the same page and appends its result")
    func retryLaterPageFailureRequestsSamePage() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        let retriedItems = characters(startingAt: 3, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 4)))
        await service.stub(page: 4, with: .suspend)
        await service.stub(page: 4, with: .failure(.unacceptableStatus(500)))
        await service.stub(page: 4, with: .suspend)
        await service.stub(page: 4, with: .page(page(items: retriedItems, nextPage: 5)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await firstPageStateChange.wait()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 4)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 4)
        await failureStateChange.wait()
        viewModel.retry()
        await service.waitForRequest(page: 4, count: 2)

        #expect(isLoadingNext(viewModel.state))

        let successStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 4)
        await successStateChange.wait()

        #expect(await service.requestedPages == [1, 4, 4])
        #expect(viewModel.itemViewStates.map(\.id) == (initialItems + retriedItems).map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("a page released after refresh is discarded")
    func stalePageReleasedAfterRefreshIsDiscarded() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        let inFlightItems = characters(startingAt: 3, count: 2)
        let refreshedItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: inFlightItems, nextPage: 3)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let initialStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await initialStateChange.wait()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 2)
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)

        await service.release(page: 1)
        await refreshTask.value
        await service.release(page: 2)

        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("a page released before the refreshed page is still discarded")
    func stalePageReleasedBeforeRefreshedPageIsDiscarded() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        let secondPageItems = characters(startingAt: 3, count: 2)
        let staleItems = characters(startingAt: 5, count: 2)
        let refreshedItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: secondPageItems, nextPage: 3)))
        await service.stub(page: 3, with: .suspend)
        await service.stub(page: 3, with: .page(page(items: staleItems, nextPage: 4)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await firstPageStateChange.wait()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 2)
        let secondPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2)
        await secondPageStateChange.wait()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 3)
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)

        await service.release(page: 3)

        #expect(viewModel.itemViewStates.map(\.id) == (initialItems + secondPageItems).map(\.id))
        #expect(isRefreshing(viewModel.state))

        let refreshedStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await refreshedStateChange.wait()
        await refreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("refresh replaces existing items rather than appending them")
    func refreshReplacesExistingItems() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        let refreshedItems = characters(startingAt: 100, count: 3)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let initialStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await initialStateChange.wait()
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)

        #expect(isRefreshing(viewModel.state))
        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))

        let refreshedStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await refreshedStateChange.wait()
        await refreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
    }

    @Test("a refresh failure preserves existing items and the cursor")
    func refreshFailurePreservesExistingItemsAndCursor() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .failure(.transport(URLError(.notConnectedToInternet))))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let initialStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await initialStateChange.wait()
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await failureStateChange.wait()
        await refreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))
        #expect(isFailedNext(viewModel.state))

        viewModel.loadNextPageIfNeeded()
        #expect(await service.requestedPages == [1, 1])
    }

    @Test("only the second of two refreshes applies")
    func onlySecondRefreshApplies() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        let firstRefreshItems = characters(startingAt: 100, count: 2)
        let secondRefreshItems = characters(startingAt: 200, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstRefreshItems, nextPage: 2)))
        await service.stub(page: 1, with: .page(page(items: secondRefreshItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let initialStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await initialStateChange.wait()
        let firstRefreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)
        let secondRefreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 3)

        await service.release(page: 1)
        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))
        let secondRefreshStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await secondRefreshStateChange.wait()
        await firstRefreshTask.value
        await secondRefreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == secondRefreshItems.map(\.id))
    }

    @Test("refresh does not return until its page finishes loading")
    func refreshWaitsForItsLoad() async {
        let service = FakeCharacterService()
        let initialItems = characters(count: 2)
        let refreshedItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let initialStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await initialStateChange.wait()

        await confirmation("refresh completion") { confirmRefreshCompletion in
            let refreshTask = Task { @MainActor in
                await viewModel.refresh()
                #expect(isLoaded(viewModel.state))
                confirmRefreshCompletion()
            }
            await service.waitForRequest(page: 1, count: 2)
            #expect(isRefreshing(viewModel.state))

            await service.release(page: 1)
            await refreshTask.value
        }
    }

    @Test("changing layout updates presentation without starting a request")
    func changingLayoutUpdatesPresentationWithoutStartingARequest() async {
        let service = FakeCharacterService()
        let viewModel = makeViewModel(service: service)

        #expect(viewModel.layout == .list)

        viewModel.selectLayout(.grid)

        #expect(viewModel.layout == .grid)
        #expect(await service.requestedPages.isEmpty)
    }

    @Test("changing layout preserves loaded items and does not re-request them")
    func changingLayoutPreservesLoadedItemsWithoutStartingAnotherRequest() async throws {
        let service = FakeCharacterService()
        let expectedItems = characters(count: 3)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: expectedItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: [], nextPage: 3)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2)

        viewModel.selectLayout(.grid)
        viewModel.itemDidAppear(lastItem)

        #expect(viewModel.layout == .grid)
        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(isLoadingNext(viewModel.state))
        #expect(await service.requestedPages == [1, 2])

        await service.release(page: 2)
    }

    @Test("persisting layout changes presentation without mutating character feature state")
    func persistingLayoutChangesOnlyPresentation() async throws {
        let service = FakeCharacterService()
        let expectedItems = characters(count: 3)
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(
            page: 1,
            filteredBy: .dead,
            with: .page(page(items: expectedItems, nextPage: 2))
        )
        await service.stub(page: 2, filteredBy: .dead, with: .suspend)
        await service.stub(page: 2, filteredBy: .dead, with: .failure(.unacceptableStatus(500)))
        await service.stub(page: 2, filteredBy: .dead, with: .suspend)
        await service.stub(
            page: 2,
            filteredBy: .dead,
            with: .page(page(items: [], nextPage: 3))
        )
        let layoutPreferenceStore = InMemoryLayoutPreferenceStore()
        let favoriteStore = InMemoryFavoriteStore()
        let viewModel = CharacterListViewModel(
            service: service,
            layoutPreferenceStore: layoutPreferenceStore,
            favoriteStore: favoriteStore
        )

        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await firstPageStateChange.wait()
        viewModel.toggleFavorite(characterID: 1)
        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2, filteredBy: .dead)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2, filteredBy: .dead)
        await failureStateChange.wait()

        viewModel.selectLayout(.grid)

        #expect(viewModel.layout == .grid)
        #expect(layoutPreferenceStore.load() == .grid)
        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(viewModel.filter == .dead)
        #expect(viewModel.isFavorite(characterID: 1))
        #expect(favoriteStore.load() == [1])
        #expect(isFailedNext(viewModel.state))
        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .dead),
                CharacterRequest(page: 2, filter: .dead)
            ]
        )

        viewModel.retry()
        await service.waitForRequest(page: 2, filteredBy: .dead, count: 2)
        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .dead),
                CharacterRequest(page: 2, filter: .dead),
                CharacterRequest(page: 2, filter: .dead)
            ]
        )

        await service.release(page: 2, filteredBy: .dead)
    }

    @Test("changing layout leaves process-local search text unchanged")
    func changingLayoutPreservesSearchText() {
        let viewModel = makeViewModel(service: FakeCharacterService())

        viewModel.updateSearchText("Morty")
        viewModel.selectLayout(.grid)

        #expect(viewModel.layout == .grid)
        #expect(viewModel.searchText == "Morty")
    }

    @Test("persisting layout during refresh preserves the rows and refresh operation")
    func persistingLayoutDuringRefreshPreservesRowsAndOperation() async {
        let service = FakeCharacterService()
        let existingItems = characters(count: 3)
        await service.stub(page: 1, with: .suspend)
        await service.stub(
            page: 1,
            with: .page(page(items: existingItems, nextPage: 2))
        )
        await service.stub(page: 1, with: .suspend)
        await service.stub(
            page: 1,
            with: .page(page(items: characters(startingAt: 10, count: 2), nextPage: 2))
        )
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await firstPageStateChange.wait()

        let refreshTask = Task { @MainActor in
            await viewModel.refresh()
        }
        await service.waitForRequest(page: 1, count: 2)

        viewModel.selectLayout(.grid)

        #expect(viewModel.layout == .grid)
        #expect(viewModel.itemViewStates.map(\.id) == existingItems.map(\.id))
        #expect(isRefreshing(viewModel.state))
        #expect(await service.requestedPages == [1, 1])

        await service.release(page: 1)
        await refreshTask.value
    }

    @Test("selecting a new filter resets paging and requests its first page")
    func selectingNewFilterResetsPagingAndRequestsFirstPage() async {
        let service = FakeCharacterService()
        let allItems = characters(count: 2)
        let deadItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: allItems, nextPage: 2)))
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(page: 1, filteredBy: .dead, with: .page(page(items: deadItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let initialStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await initialStateChange.wait()
        viewModel.selectLayout(.grid)

        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)

        #expect(viewModel.filter == .dead)
        #expect(viewModel.layout == .grid)
        #expect(viewModel.itemViewStates.isEmpty)
        #expect(isLoadingFirst(viewModel.state))
        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .all),
                CharacterRequest(page: 1, filter: .dead)
            ]
        )

        let filteredStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await filteredStateChange.wait()

        #expect(viewModel.itemViewStates.map(\.id) == deadItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("selecting the active filter does not start a request")
    func selectingActiveFilterDoesNotStartRequest() async {
        let service = FakeCharacterService()
        let viewModel = makeViewModel(service: service)

        viewModel.selectFilter(.all)

        #expect(viewModel.filter == .all)
        #expect(await service.requestedRequests.isEmpty)
    }

    @Test("a stale response from the previous filter is discarded")
    func staleResponseFromPreviousFilterIsDiscarded() async {
        let service = FakeCharacterService()
        let staleItems = characters(count: 2)
        let deadItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: staleItems, nextPage: 2)))
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(page: 1, filteredBy: .dead, with: .page(page(items: deadItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)

        let filteredStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await service.release(page: 1, filteredBy: .dead)
        await filteredStateChange.wait()

        #expect(viewModel.filter == .dead)
        #expect(viewModel.itemViewStates.map(\.id) == deadItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("retrying a filtered first-page failure uses the selected filter")
    func retryingFilteredFirstPageFailureUsesSelectedFilter() async {
        let service = FakeCharacterService()
        let deadItems = characters(startingAt: 100, count: 2)
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(page: 1, filteredBy: .dead, with: .failure(.unacceptableStatus(500)))
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(page: 1, filteredBy: .dead, with: .page(page(items: deadItems, nextPage: 2)))
        let viewModel = makeViewModel(service: service)

        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await failureStateChange.wait()
        viewModel.retry()
        await service.waitForRequest(page: 1, filteredBy: .dead, count: 2)

        let successStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await successStateChange.wait()

        #expect(
            await service.requestedRequests == [
                CharacterRequest(page: 1, filter: .dead),
                CharacterRequest(page: 1, filter: .dead)
            ]
        )
        #expect(viewModel.itemViewStates.map(\.id) == deadItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("a filtered first-page 404 enters the no-results state")
    func filteredFirstPageNotFoundEntersNoResultsState() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(page: 1, filteredBy: .dead, with: .failure(.unacceptableStatus(404)))
        let viewModel = makeViewModel(service: service)

        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await stateChange.wait()

        #expect(viewModel.itemViewStates.isEmpty)
        #expect(isNoResults(viewModel.state))
    }

    @Test("a later-page 404 remains a recoverable failure")
    func filteredLaterPageNotFoundRemainsFailure() async throws {
        let service = FakeCharacterService()
        let deadItems = characters(count: 2)
        await service.stub(page: 1, filteredBy: .dead, with: .suspend)
        await service.stub(page: 1, filteredBy: .dead, with: .page(page(items: deadItems, nextPage: 2)))
        await service.stub(page: 2, filteredBy: .dead, with: .suspend)
        await service.stub(page: 2, filteredBy: .dead, with: .failure(.unacceptableStatus(404)))
        let viewModel = makeViewModel(service: service)

        viewModel.selectFilter(.dead)
        await service.waitForRequest(page: 1, filteredBy: .dead)
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1, filteredBy: .dead)
        await firstPageStateChange.wait()

        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2, filteredBy: .dead)
        let failureStateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 2, filteredBy: .dead)
        await failureStateChange.wait()

        #expect(viewModel.itemViewStates.map(\.id) == deadItems.map(\.id))
        #expect(isFailedNext(viewModel.state))
    }

    private func page(items: [Character], nextPage: Int?) -> Page<Character> {
        Page(items: items, nextPage: nextPage, totalPages: nextPage == nil ? 1 : nextPage ?? 1)
    }

    private func makeViewModel(
        service: any CharacterService,
        prefetchDistance: Int = CharacterListViewModel.prefetchDistance
    ) -> CharacterListViewModel {
        CharacterListViewModel(
            service: service,
            layoutPreferenceStore: InMemoryLayoutPreferenceStore(),
            favoriteStore: InMemoryFavoriteStore(),
            prefetchDistance: prefetchDistance
        )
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

    private func isLoaded(_ state: CharacterListState) -> Bool {
        if case .loaded = state {
            return true
        }
        return false
    }

    private func isEndOfFeed(_ state: CharacterListState) -> Bool {
        if case .endOfFeed = state {
            return true
        }
        return false
    }

    private func isLoadingNext(_ state: CharacterListState) -> Bool {
        if case .loadingNext = state {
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

    private func isFailedNext(_ state: CharacterListState) -> Bool {
        if case .failedNext = state {
            return true
        }
        return false
    }

    private func isLoadingFirst(_ state: CharacterListState) -> Bool {
        if case .loadingFirst = state {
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

    private func isOfflineFirstPageFailure(_ state: CharacterListState) -> Bool {
        guard case let .failedFirst(.transport(error)) = state else {
            return false
        }
        return error.code == .notConnectedToInternet
    }

    @MainActor
    private final class InMemoryLayoutPreferenceStore: CharacterListLayoutPreferenceStore {
        private var layout: CharacterListLayout?

        func load() -> CharacterListLayout? {
            layout
        }

        func save(_ layout: CharacterListLayout) {
            self.layout = layout
        }
    }

    @MainActor
    private final class InMemoryFavoriteStore: CharacterFavoriteStore {
        private var favoriteCharacterIDs: Set<Int> = []

        func load() -> Set<Int> {
            favoriteCharacterIDs
        }

        func save(_ favoriteCharacterIDs: Set<Int>) {
            self.favoriteCharacterIDs = favoriteCharacterIDs
        }
    }
}
