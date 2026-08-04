import Foundation

struct CharacterDTO: Decodable, Sendable {
    private let id: Int
    private let name: String
    private let status: String
    private let species: String
    private let gender: String
    private let origin: PlaceDTO
    private let location: PlaceDTO
    private let image: String

    func model() throws(DecodingError) -> Character {
        guard let imageURL = URL(
            string: image,
            encodingInvalidCharacters: false
        ) else {
            throw DecodingError.dataCorrupted(
                .init(
                    codingPath: [CodingKeys.image],
                    debugDescription: "Character image is not a valid URL."
                )
            )
        }

        return Character(
            id: id,
            name: name,
            status: Status(apiValue: status),
            species: species,
            gender: gender,
            origin: Place(name: origin.name, url: origin.url),
            location: Place(name: location.name, url: location.url),
            imageURL: imageURL
        )
    }

    private struct PlaceDTO: Decodable, Sendable {
        let name: String
        let url: String
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case status
        case species
        case gender
        case origin
        case location
        case image
    }
}
