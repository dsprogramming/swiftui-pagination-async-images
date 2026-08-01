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
        let viewModel = CharacterListViewModel(service: service)

        viewModel.loadFirstPage()

        await service.waitForRequest(page: 1)
        #expect(await service.requestedPages == [1])

        await service.release(page: 1)
    }

    @Test("a successful first page with a cursor enters the loaded state")
    func successfulFirstPageEntersLoadedState() async {
        let service = FakeCharacterService()
        let expectedItems = characters(count: 20)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: expectedItems, nextPage: 2)))
        let viewModel = CharacterListViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()

        #expect(viewModel.items.map(\.id) == expectedItems.map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("a trigger after the first page requests and appends the next page")
    func triggerRequestsAndAppendsNextPage() async {
        let service = FakeCharacterService()
        let firstPageItems = characters(count: 3)
        let secondPageItems = characters(startingAt: 4, count: 2)
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: firstPageItems, nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: secondPageItems, nextPage: 3)))
        let viewModel = CharacterListViewModel(service: service)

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

        #expect(await service.requestedPages == [1, 2])
        #expect(viewModel.items.map(\.id) == (firstPageItems + secondPageItems).map(\.id))
        #expect(isLoaded(viewModel.state))
    }

    @Test("repeated triggers while a page is loading make one request")
    func repeatedTriggersWhileLoadingMakeOneRequest() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .page(page(items: characters(count: 2), nextPage: 2)))
        await service.stub(page: 2, with: .suspend)
        await service.stub(page: 2, with: .page(page(items: [], nextPage: 3)))
        let viewModel = CharacterListViewModel(service: service)

        viewModel.loadFirstPage()
        let firstPageStateChange = CharacterListStateObserver(observing: viewModel)
        await firstPageStateChange.wait()
        viewModel.loadNextPageIfNeeded()
        viewModel.loadNextPageIfNeeded()
        viewModel.loadNextPageIfNeeded()
        await service.waitForRequest(page: 2)

        #expect(await service.requestedPages == [1, 2])

        await service.release(page: 2)
    }

    @Test("a page without a cursor ends the feed and ignores later triggers")
    func pageWithoutCursorEndsTheFeed() async {
        let service = FakeCharacterService()
        await service.stub(page: 1, with: .suspend)
        await service.stub(page: 1, with: .page(page(items: characters(count: 3), nextPage: nil)))
        let viewModel = CharacterListViewModel(service: service)

        viewModel.loadFirstPage()
        await service.waitForRequest(page: 1)
        let stateChange = CharacterListStateObserver(observing: viewModel)
        await service.release(page: 1)
        await stateChange.wait()
        viewModel.loadNextPageIfNeeded()

        #expect(isEndOfFeed(viewModel.state))
        #expect(await service.requestedPages == [1])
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
}
