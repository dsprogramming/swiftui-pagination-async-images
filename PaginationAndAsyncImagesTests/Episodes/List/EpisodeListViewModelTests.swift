import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("EpisodeListViewModel")
@MainActor
struct EpisodeListViewModelTests {
    @Test("reappearing keeps the in-flight first page and requests it only once")
    func repeatedFirstLoadKeepsOneRequest() async {
        let service = FakeEpisodeService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: episodes(count: 2), nextPage: 2)))
        let viewModel = EpisodeListViewModel(service: service)

        viewModel.loadFirstPage()
        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)

        #expect(await service.requestedPages == [1])

        let stateChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(isLoaded(viewModel.state))
    }

    @Test("a successful first page exposes display-ready items")
    func successfulFirstPageExposesItems() async {
        let service = FakeEpisodeService()
        let expectedItems = episodes(count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: expectedItems, nextPage: 2)))
        let viewModel = EpisodeListViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(viewModel.itemViewStates.map(\.id) == expectedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("the last item requests and appends the next page")
    func lastItemRequestsAndAppendsNextPage() async throws {
        let service = FakeEpisodeService()
        let firstItems = episodes(count: 2)
        let nextItems = episodes(startingAt: 3, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: nextItems, nextPage: 3)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2)
        let stateChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 2)
        await stateChange.wait()

        #expect(await service.requestedPages == [1, 2])
        #expect(viewModel.itemViewStates.map(\.id) == (firstItems + nextItems).map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("repeated next-page triggers share one request")
    func repeatedTriggersShareOneRequest() async throws {
        let service = FakeEpisodeService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: episodes(count: 2), nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: episodes(startingAt: 3, count: 2), nextPage: 3)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)
        viewModel.itemDidAppear(lastItem)
        viewModel.itemDidAppear(lastItem)
        await service.waitForRequest(page: 2)

        #expect(await service.requestedPages == [1, 2])
        #expect(isLoadingNext(viewModel.state))
        await service.release(page: 2)
    }

    @Test("a page without a cursor ends the feed")
    func pageWithoutCursorEndsFeed() async throws {
        let service = FakeEpisodeService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: episodes(count: 2), nextPage: nil)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        let lastItem = try #require(viewModel.itemViewStates.last)
        viewModel.itemDidAppear(lastItem)

        #expect(isEndOfFeed(viewModel.state))
        #expect(await service.requestedPages == [1])
    }

    @Test("a first-page failure retries the same operation")
    func firstPageFailureRetriesFirstPage() async {
        let service = FakeEpisodeService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .failure(.transport(URLError(.notConnectedToInternet))))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: episodes(count: 2), nextPage: 2)))
        let viewModel = EpisodeListViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let failureChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await failureChange.wait()

        #expect(isFailedFirst(viewModel.state))
        viewModel.retry()
        await service.waitForRequest(page: 1, count: 2)
        #expect(await service.requestedPages == [1, 1])
        await service.release(page: 1)
    }

    @Test("a next-page failure preserves items and retries that page")
    func nextPageFailurePreservesItemsAndRetries() async throws {
        let service = FakeEpisodeService()
        let firstItems = episodes(count: 2)
        let nextItems = episodes(startingAt: 3, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .failure(.unacceptableStatus(500)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: nextItems, nextPage: 3)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        viewModel.itemDidAppear(try #require(viewModel.itemViewStates.last))
        await service.waitForRequest(page: 2)
        let failureChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 2)
        await failureChange.wait()

        #expect(isFailedNext(viewModel.state))
        #expect(viewModel.itemViewStates.map(\.id) == firstItems.map(\.id))

        viewModel.retry()
        await service.waitForRequest(page: 2, count: 2)
        let successChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 2)
        await successChange.wait()

        #expect(await service.requestedPages == [1, 2, 2])
        #expect(viewModel.itemViewStates.map(\.id) == (firstItems + nextItems).map(\.id))
    }

    @Test("refresh has its own state, preserves items, and replaces them on success")
    func refreshPreservesThenReplacesItems() async {
        let service = FakeEpisodeService()
        let initialItems = episodes(count: 2)
        let refreshedItems = episodes(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)

        #expect(isRefreshing(viewModel.state))
        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))

        let stateChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()
        await refreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("a superseded next page cannot overwrite a refresh")
    func staleNextPageCannotOverwriteRefresh() async throws {
        let service = FakeEpisodeService()
        let initialItems = episodes(count: 2)
        let staleItems = episodes(startingAt: 3, count: 2)
        let refreshedItems = episodes(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: staleItems, nextPage: 3)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        viewModel.itemDidAppear(try #require(viewModel.itemViewStates.last))
        await service.waitForRequest(page: 2)
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)

        await service.release(page: 2)
        #expect(isRefreshing(viewModel.state))
        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))

        let stateChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()
        await refreshTask.value

        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
    }

    @Test("a failed refresh retries page 1 rather than the old cursor")
    func failedRefreshRetriesPageOne() async {
        let service = FakeEpisodeService()
        let initialItems = episodes(count: 2)
        let refreshedItems = episodes(startingAt: 100, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: initialItems, nextPage: 2)))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .failure(.transport(URLError(.timedOut))))
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: refreshedItems, nextPage: 2)))
        let viewModel = EpisodeListViewModel(service: service)

        await loadFirstPage(of: viewModel, using: service)
        let refreshTask = Task { await viewModel.refresh() }
        await service.waitForRequest(page: 1, count: 2)
        let failureChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await failureChange.wait()
        await refreshTask.value

        #expect(isFailedNext(viewModel.state))
        #expect(viewModel.itemViewStates.map(\.id) == initialItems.map(\.id))

        viewModel.retry()
        await service.waitForRequest(page: 1, count: 3)
        let successChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await successChange.wait()

        #expect(await service.requestedPages == [1, 1, 1])
        #expect(viewModel.itemViewStates.map(\.id) == refreshedItems.map(\.id))
    }

    private func loadFirstPage(
        of viewModel: EpisodeListViewModel,
        using service: FakeEpisodeService
    ) async {
        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = EpisodeListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()
    }

    private func page(items: [Episode], nextPage: Int?) -> Page<Episode> {
        Page(items: items, nextPage: nextPage, totalPages: nextPage == nil ? 1 : nextPage ?? 1)
    }

    private func episodes(startingAt start: Int = 1, count: Int) -> [Episode] {
        (start..<(start + count)).map { identifier in
            Episode(
                id: identifier,
                name: "Episode \(identifier)",
                episodeCode: "S01E\(identifier)",
                airDate: "December \(identifier), 2013"
            )
        }
    }

    private func isLoaded(_ state: EpisodeListState) -> Bool {
        if case .loaded = state { return true }
        return false
    }

    private func isLoadingNext(_ state: EpisodeListState) -> Bool {
        if case .loadingNext = state { return true }
        return false
    }

    private func isRefreshing(_ state: EpisodeListState) -> Bool {
        if case .refreshing = state { return true }
        return false
    }

    private func isFailedFirst(_ state: EpisodeListState) -> Bool {
        if case .failedFirst = state { return true }
        return false
    }

    private func isFailedNext(_ state: EpisodeListState) -> Bool {
        if case .failedNext = state { return true }
        return false
    }

    private func isEndOfFeed(_ state: EpisodeListState) -> Bool {
        if case .endOfFeed = state { return true }
        return false
    }
}
