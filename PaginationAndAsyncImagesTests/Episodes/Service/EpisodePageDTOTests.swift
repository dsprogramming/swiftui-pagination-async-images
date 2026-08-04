import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("EpisodePageDTO")
struct EpisodePageDTOTests {
    @Test("the captured first page decodes and maps its server cursor")
    func capturedFirstPageDecodesAndMaps() throws {
        let page = try decodedCapturedPage()

        #expect(page.items.count == 1)
        #expect(page.totalPages == 3)
        #expect(page.nextPage == 2)
    }

    @Test("mapping retains list fields and excludes episode character URLs")
    func mappingRetainsOnlyListFields() throws {
        let episode = try #require(decodedCapturedPage().items.first)

        #expect(episode.id == 1)
        #expect(episode.name == "Pilot")
        #expect(episode.episodeCode == "S01E01")
        #expect(episode.airDate == "December 2, 2013")

        let propertyNames = Set(
            Mirror(reflecting: episode).children.compactMap(\.label)
        )
        #expect(
            propertyNames
                == Set(["id", "name", "episodeCode", "airDate"])
        )
    }

    @Test("a missing cursor ends the episode feed")
    func missingCursorEndsFeed() throws {
        let fixture = try FixtureLoader.data(named: "episode-page-1")
        let source = String(decoding: fixture, as: UTF8.self)
        let data = Data(
            source.replacingOccurrences(
                of: "\"next\": \"https://rickandmortyapi.com/api/episode?page=2\"",
                with: "\"next\": null"
            ).utf8
        )

        let pageDTO = try JSONDecoder().decode(EpisodePageDTO.self, from: data)

        #expect(try pageDTO.model().nextPage == nil)
    }

    @Test("a malformed episode response is a decoding error")
    func malformedResponseIsDecodingError() throws {
        let data = try FixtureLoader.data(named: "episode-malformed")

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(EpisodePageDTO.self, from: data)
        }
    }

    private func decodedCapturedPage() throws -> Page<Episode> {
        let data = try FixtureLoader.data(named: "episode-page-1")
        let pageDTO = try JSONDecoder().decode(EpisodePageDTO.self, from: data)
        return try pageDTO.model()
    }
}
