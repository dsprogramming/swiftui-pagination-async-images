import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CharacterListItemViewState")
struct CharacterListItemViewStateTests {
    @Test("a character maps to display-ready list content")
    func characterMapsToDisplayReadyListContent() {
        let character = Character(
            id: 42,
            name: "Summer Smith",
            status: .dead,
            species: "Human",
            gender: "Female",
            origin: Place(name: "Earth", url: ""),
            location: Place(name: "Earth", url: ""),
            imageURL: URL(fileURLWithPath: "/summer.png")
        )

        let viewState = CharacterListItemViewState(character: character, isFavorite: false)

        #expect(viewState.id == 42)
        #expect(viewState.character == character)
        #expect(viewState.name == "Summer Smith")
        #expect(viewState.species == "Human")
        #expect(viewState.statusTitle == String(localized: "character.status.dead"))
        #expect(viewState.imageURL == URL(fileURLWithPath: "/summer.png"))
        #expect(viewState.accessibilityLabel == "Summer Smith, Human, Dead")
        #expect(viewState.accessibilityIdentifier == "character-list-item-42")
    }
}
