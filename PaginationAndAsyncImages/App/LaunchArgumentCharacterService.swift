import Foundation

nonisolated struct LaunchArgumentCharacterService: CharacterService, Sendable {
    private static let pageSize = 20
    private static let totalPages = 2

    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter,
        matching name: String?
    ) async throws -> Page<Character> {
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedName = trimmedName?.isEmpty == false ? trimmedName : nil
        let matchingCharacters = allCharacters(status: status(for: filter)).filter { character in
            guard let normalizedName else {
                return true
            }
            return character.name.range(of: normalizedName, options: .caseInsensitive) != nil
        }
        let pageStartIndex = (page - 1) * Self.pageSize
        guard pageStartIndex >= 0, pageStartIndex < matchingCharacters.count else {
            throw APIError.unacceptableStatus(404)
        }

        let pageEndIndex = min(pageStartIndex + Self.pageSize, matchingCharacters.count)
        return Page(
            items: Array(matchingCharacters[pageStartIndex..<pageEndIndex]),
            nextPage: pageEndIndex < matchingCharacters.count ? page + 1 : nil,
            totalPages: (matchingCharacters.count + Self.pageSize - 1) / Self.pageSize
        )
    }

    private func allCharacters(status: Status) -> [Character] {
        (1...(Self.pageSize * Self.totalPages)).map { id in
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
