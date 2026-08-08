import Foundation

struct CharacterListItemViewState: Identifiable, Equatable, Sendable {
    let character: Character
    let name: String
    let species: String
    let statusTitle: String
    let imageURL: URL
    let isFavorite: Bool
    let accessibilityLabel: String
    let accessibilityIdentifier: String

    var id: Int {
        character.id
    }

    init(character: Character, isFavorite: Bool) {
        self.character = character
        name = character.name
        species = character.species
        statusTitle = Self.statusTitle(for: character.status)
        imageURL = character.imageURL
        self.isFavorite = isFavorite
        accessibilityLabel = String(
            format: String(localized: "character-list-item.accessibility-label"),
            locale: .current,
            character.name,
            character.species,
            statusTitle
        )
        accessibilityIdentifier = "character-list-item-\(character.id)"
    }

    private static func statusTitle(for status: Status) -> String {
        switch status {
        case .alive:
            String(localized: "character.status.alive")
        case .dead:
            String(localized: "character.status.dead")
        case .unknown:
            String(localized: "character.status.unknown")
        }
    }
}
