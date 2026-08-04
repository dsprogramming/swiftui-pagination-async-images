import Foundation

nonisolated struct LaunchArgumentCharacterService: CharacterService, Sendable {
    private static let pageSize = 20
    private static let totalPages = 2

    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter
    ) async throws -> Page<Character> {
        guard (1...Self.totalPages).contains(page) else {
            throw APIError.unacceptableStatus(404)
        }

        return Page(
            items: characters(on: page, status: status(for: filter)),
            nextPage: page < Self.totalPages ? page + 1 : nil,
            totalPages: Self.totalPages
        )
    }

    private func characters(on page: Int, status: Status) -> [Character] {
        let firstID = (page - 1) * Self.pageSize + 1
        return (firstID..<(firstID + Self.pageSize)).map { id in
            Character(
                id: id,
                name: String(
                    format: String(localized: "ui-test.character-name"),
                    locale: .current,
                    id
                ),
                status: status,
                species: String(localized: "ui-test.character-species"),
                gender: String(localized: "ui-test.character-gender"),
                origin: Place(
                    name: String(localized: "ui-test.character-origin"),
                    url: ""
                ),
                location: Place(
                    name: String(localized: "ui-test.character-location"),
                    url: ""
                ),
                imageURL: URL(fileURLWithPath: "/")
            )
        }
    }

    private func status(for filter: CharacterStatusFilter) -> Status {
        switch filter {
        case .all, .alive:
            .alive
        case .dead:
            .dead
        case .unknown:
            .unknown
        }
    }
}
