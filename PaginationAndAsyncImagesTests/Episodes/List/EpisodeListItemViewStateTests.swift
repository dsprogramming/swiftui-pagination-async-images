import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("EpisodeListItemViewState")
struct EpisodeListItemViewStateTests {
    @Test("an episode maps to localized accessible list content")
    func episodeMapsToAccessibleListContent() {
        let episode = Episode(
            id: 42,
            name: "The Answer",
            episodeCode: "S02E05",
            airDate: "January 1, 2026"
        )

        let viewState = EpisodeListItemViewState(episode: episode)

        #expect(viewState.id == 42)
        #expect(viewState.episodeText == "Episode: S02E05")
        #expect(viewState.title == "The Answer")
        #expect(viewState.airDate == "January 1, 2026")
        #expect(
            viewState.accessibilityLabel
                == "Episode: S02E05, The Answer, January 1, 2026"
        )
        #expect(viewState.accessibilityIdentifier == "episode-list-item-42")
    }
}
