struct EpisodePageDTO: Decodable, Sendable {
    private let info: InfoDTO
    private let results: [EpisodeDTO]

    func model() throws(DecodingError) -> Page<Episode> {
        Page(
            items: results.map { $0.model() },
            nextPage: try parseNextPage(from: info.next),
            totalPages: info.pages
        )
    }

    private struct InfoDTO: Decodable, Sendable {
        let pages: Int
        let next: String?
    }
}
