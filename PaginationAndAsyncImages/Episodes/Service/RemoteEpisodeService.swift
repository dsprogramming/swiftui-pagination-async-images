import Foundation
import OSLog

nonisolated struct RemoteEpisodeService: EpisodeService, Sendable {
    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "networking"
    )

    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    func episodes(page: Int) async throws -> Page<Episode> {
        let endpoint = Endpoint(
            path: "episode",
            queryItems: [
                URLQueryItem(name: "page", value: String(page))
            ]
        )

        let response: EpisodePageDTO = try await client.send(
            endpoint: endpoint,
            as: EpisodePageDTO.self
        )

        do {
            return try response.model()
        } catch let error {
            Self.logger.error("Failed to map API response into an episode page.")
            throw APIError.decoding(error)
        }
    }
}
