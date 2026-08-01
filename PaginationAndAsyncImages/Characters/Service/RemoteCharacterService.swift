import Foundation

nonisolated struct RemoteCharacterService: CharacterService, Sendable {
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
            throw APIError.decoding(error)
        }
    }
}
