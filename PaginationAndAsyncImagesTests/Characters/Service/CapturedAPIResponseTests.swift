import Foundation
import Testing

@Suite("CapturedAPIResponse")
struct CapturedAPIResponseTests {
    @Test("the captured out-of-range response preserves the verified 404 payload")
    func outOfRangeResponsePreservesPayload() throws {
        let data = try FixtureLoader.data(
            named: "character-page-out-of-range-404"
        )
        let payload = try JSONDecoder().decode(ErrorPayload.self, from: data)

        #expect(payload.error == "There is nothing here")
    }

    private struct ErrorPayload: Decodable {
        let error: String
    }
}
