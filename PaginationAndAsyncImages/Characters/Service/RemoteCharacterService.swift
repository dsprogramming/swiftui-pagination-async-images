import Foundation
import OSLog

nonisolated struct RemoteCharacterService: CharacterService, Sendable {
    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "networking"
    )

    private let client: APIClient

    init(client: APIClient) {
        self.client = client
    }

    /// Requests one character page and keeps wire-to-model mapping at the service boundary.
    /// Mapping failures are contract failures and therefore remain `APIError.decoding`.
    func characters(page: Int) async throws -> Page<Character> {
        let endpoint = Endpoint(
            path: "character",
            queryItems: [URLQueryItem(name: "page", value: String(page))]
        )
        let response: CharacterPageDTO = try await client.send(
            endpoint: endpoint,
            as: CharacterPageDTO.self
        )

        do {
            return try response.model()
        } catch let error {
            Self.logger.error("Failed to map API response into a character page.")
            throw APIError.decoding(error)
        }
    }
}
