import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("Endpoint")
struct EndpointTests {
    @Test("a path and query items build the expected URL components")
    func pathAndQueryItemsBuildURLComponents() throws {
        let baseURL = try #require(URL(string: "https://example.com/api"))
        let endpoint = Endpoint(
            path: "character",
            queryItems: [URLQueryItem(name: "page", value: "3")]
        )

        let url = try #require(endpoint.url(relativeTo: baseURL))
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))

        #expect(components.path == "/api/character")
        #expect(components.queryItems == [URLQueryItem(name: "page", value: "3")])
    }
}
