import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CharacterRow")
struct CharacterRowTests {
    @Test("the accessibility label combines name species and status")
    func accessibilityLabelCombinesVisibleCharacterDetails() {
        let row = CharacterRow(character: character(id: 42, name: "Birdperson", status: .alive, species: "Bird-Person"))

        #expect(row.accessibilityLabel == "Birdperson, Bird-Person, Alive")
    }

    @Test("the accessibility identifier is stable for the character")
    func accessibilityIdentifierIsStableForTheCharacter() {
        let row = CharacterRow(character: character(id: 42, name: "Birdperson", status: .alive, species: "Bird-Person"))

        #expect(row.accessibilityIdentifier == "character-row-42")
    }

    private func character(id: Int, name: String, status: Status, species: String) -> Character {
        Character(
            id: id,
            name: name,
            status: status,
            species: species,
            gender: "Unknown",
            origin: Place(name: "Unknown", url: ""),
            location: Place(name: "Unknown", url: ""),
            imageURL: URL(fileURLWithPath: "/")
        )
    }
}
