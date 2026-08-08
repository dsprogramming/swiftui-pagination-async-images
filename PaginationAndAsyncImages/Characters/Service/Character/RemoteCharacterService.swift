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

    /// Requests one character page for the selected filter and name query and keeps
    /// wire-to-model mapping at the service boundary.
    /// Mapping failures are contract failures and therefore remain `APIError.decoding`.
    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter,
        matching name: String?
    ) async throws -> Page<Character> {
        var queryItems = [
            URLQueryItem(name: "page", value: String(page))
        ]

        if let status = Self.statusQueryValue(for: filter) {
            queryItems.append(
                URLQueryItem(name: "status", value: status)
            )
        }

        let normalizedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let normalizedName, !normalizedName.isEmpty {
            queryItems.append(
                URLQueryItem(name: "name", value: normalizedName)
            )
        }

        let endpoint = Endpoint(
            path: "character",
            queryItems: queryItems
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

    private static func statusQueryValue(
        for filter: CharacterStatusFilter
    ) -> String? {
        switch filter {
        case .all:
            nil
        case .alive:
            "alive"
        case .dead:
            "dead"
        case .unknown:
            "unknown"
        }
    }
}
