import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CharacterPageDTO")
struct CharacterPageDTOTests {
    @Test("the captured first page decodes and maps its server cursor")
    func capturedFirstPageDecodesAndMaps() throws {
        let page = try decodedCapturedPage()

        #expect(page.items.count == 20)
        #expect(page.totalPages == 42)
        #expect(page.nextPage == 2)
    }

    @Test("mapping retains model fields and excludes unused wire fields")
    func mappingRetainsOnlyModelFields() throws {
        let character = try #require(decodedCapturedPage().items.first)

        #expect(character.id == 1)
        #expect(character.name == "Rick Sanchez")
        #expect(character.status == .alive)
        #expect(character.species == "Human")
        #expect(character.gender == "Male")
        #expect(character.origin.name == "Earth (C-137)")
        #expect(character.origin.url == "https://rickandmortyapi.com/api/location/1")
        #expect(character.location.name == "Citadel of Ricks")
        #expect(character.location.url == "https://rickandmortyapi.com/api/location/3")
        #expect(
            character.imageURL.absoluteString
                == "https://rickandmortyapi.com/api/character/avatar/1.jpeg"
        )

        let propertyNames = Set(
            Mirror(reflecting: character).children.compactMap(\.label)
        )
        #expect(
            propertyNames
                == Set([
                    "id",
                    "name",
                    "status",
                    "species",
                    "gender",
                    "origin",
                    "location",
                    "imageURL"
                ])
        )
    }

    @Test("an empty place URL decodes and maps without loss")
    func emptyPlaceURLDecodes() throws {
        let morty = try #require(
            decodedCapturedPage().items.first(where: { $0.id == 2 })
        )

        #expect(morty.origin.name == "unknown")
        #expect(morty.origin.url.isEmpty)
    }

    @Test("an invalid image value is surfaced as a decoding error")
    func invalidImageValueThrowsDecodingError() throws {
        let data = Data(
            #"{"id":1,"name":"Rick","status":"Alive","species":"Human","gender":"Male","origin":{"name":"Earth","url":""},"location":{"name":"Earth","url":""},"image":"%"}"#.utf8
        )
        let characterDTO = try JSONDecoder().decode(CharacterDTO.self, from: data)

        #expect(throws: DecodingError.self) {
            try characterDTO.model()
        }
    }

    private func decodedCapturedPage() throws -> Page<Character> {
        let data = try FixtureLoader.data(named: "character-page-1")
        let pageDTO = try JSONDecoder().decode(CharacterPageDTO.self, from: data)
        return try pageDTO.model()
    }
}
