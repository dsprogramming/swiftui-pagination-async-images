import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("CacheKey")
struct CacheKeyTests {
    @Test(
        "URLs with equivalent normalised forms produce the same key",
        arguments: [
            CacheKeyCase(
                first: "https://x.com/a.jpg",
                second: "HTTPS://X.COM/a.jpg",
                shouldMatch: true
            ),
            CacheKeyCase(
                first: "https://x.com/a.jpg",
                second: "https://x.com/A.jpg",
                shouldMatch: false
            ),
            CacheKeyCase(
                first: "https://x.com/a.jpg",
                second: "https://x.com:443/a.jpg",
                shouldMatch: true
            ),
            CacheKeyCase(
                first: "https://x.com/a.jpg#top",
                second: "https://x.com/a.jpg",
                shouldMatch: true
            ),
            CacheKeyCase(
                first: "https://x.com/a?b=1&c=2",
                second: "https://x.com/a?c=2&b=1",
                shouldMatch: true
            ),
            CacheKeyCase(
                first: "https://x.com/a/",
                second: "https://x.com/a",
                shouldMatch: false
            )
        ]
    )
    func equivalentURLsProduceExpectedKeys(_ testCase: CacheKeyCase) throws {
        let firstURL = try #require(URL(string: testCase.first))
        let secondURL = try #require(URL(string: testCase.second))

        #expect((CacheKey(firstURL) == CacheKey(secondURL)) == testCase.shouldMatch)
    }

    struct CacheKeyCase: Sendable {
        let first: String
        let second: String
        let shouldMatch: Bool
    }
}
