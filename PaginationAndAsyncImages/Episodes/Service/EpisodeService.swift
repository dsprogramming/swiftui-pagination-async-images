nonisolated protocol EpisodeService: Sendable {
    func episodes(page: Int) async throws -> Page<Episode>
}
