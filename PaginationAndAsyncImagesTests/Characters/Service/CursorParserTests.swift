import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CursorParser")
struct CursorParserTests {
    @Test("a valid cursor returns its page query value")
    func validCursorReturnsPage() throws {
        let nextPage = try parseNextPage(
            from: "https://rickandmortyapi.com/api/character?page=2"
        )

        #expect(nextPage == 2)
    }

    @Test("a null cursor represents the end of the feed")
    func nullCursorReturnsNil() throws {
        #expect(try parseNextPage(from: nil) == nil)
    }

    @Test("a cursor without a page query is a decoding error")
    func missingPageQueryThrows() {
        #expect(throws: DecodingError.self) {
            try parseNextPage(from: "https://rickandmortyapi.com/api/character")
        }
    }

    @Test("a cursor with a non-integer page query is a decoding error")
    func nonIntegerPageQueryThrows() {
        #expect(throws: DecodingError.self) {
            try parseNextPage(
                from: "https://rickandmortyapi.com/api/character?page=two"
            )
        }
    }

    @Test("a malformed cursor URL is a decoding error")
    func malformedCursorURLThrows() {
        #expect(throws: DecodingError.self) {
            try parseNextPage(from: "://not-a-url?page=2")
        }
    }
}
