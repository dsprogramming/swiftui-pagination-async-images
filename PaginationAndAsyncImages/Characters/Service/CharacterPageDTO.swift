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

/// Returns `nil` only when the API supplies no cursor; malformed cursor links are decoding
/// failures so a contract change cannot silently truncate the feed.
func parseNextPage(from cursor: String?) throws(DecodingError) -> Int? {
    guard let cursor else {
        return nil
    }

    guard
        let components = URLComponents(string: cursor),
        components.scheme != nil,
        components.host != nil
    else {
        throw cursorDecodingError("The next-page cursor is not a valid absolute URL.")
    }

    guard
        let pageValue = components.queryItems?.first(where: { $0.name == "page" })?.value,
        let page = Int(pageValue)
    else {
        throw cursorDecodingError("The next-page cursor has no integer page query value.")
    }

    return page
}

private func cursorDecodingError(_ description: String) -> DecodingError {
    .dataCorrupted(
        .init(
            codingPath: [],
            debugDescription: description
        )
    )
}
