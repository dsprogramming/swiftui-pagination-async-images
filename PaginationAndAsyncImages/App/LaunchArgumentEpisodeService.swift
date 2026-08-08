import Foundation

nonisolated struct LaunchArgumentEpisodeService: EpisodeService, Sendable {
    private static let pageSize = 20
    private static let totalPages = 2

    func episodes(page: Int) async throws -> Page<Episode> {
        guard (1...Self.totalPages).contains(page) else {
            throw APIError.unacceptableStatus(404)
        }

        return Page(
            items: episodes(on: page),
            nextPage: page < Self.totalPages ? page + 1 : nil,
            totalPages: Self.totalPages
        )
    }

    private func episodes(on page: Int) -> [Episode] {
        let firstID = (page - 1) * Self.pageSize + 1
        return (firstID..<(firstID + Self.pageSize)).map { id in
            Episode(
                id: id,
                name: String(
                    format: String(localized: "ui-test.episode-name"),
                    locale: .current,
                    id
                ),
                episodeCode: String(format: "S01E%02d", id),
                airDate: String(localized: "ui-test.episode-air-date")
            )
        }
    }
}
