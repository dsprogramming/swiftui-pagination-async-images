import Foundation

struct CharacterPageDTO: Decodable, Sendable {
    private let info: InfoDTO
    private let results: [CharacterDTO]

    func model() throws(DecodingError) -> Page<Character> {
        var characters: [Character] = []
        characters.reserveCapacity(results.count)

        for result in results {
            characters.append(try result.model())
        }

        return Page(
            items: characters,
            nextPage: try parseNextPage(from: info.next),
            totalPages: info.pages
        )
    }

    private struct InfoDTO: Decodable, Sendable {
        let pages: Int
        let next: String?
    }
}
