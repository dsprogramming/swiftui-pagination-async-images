import Foundation
import Testing
@testable import PaginationAndAsyncImages

extension NetworkBoundaryTests {
    @Suite("RemoteEpisodeService")
    struct RemoteEpisodeServiceTests {
        @Test("a successful response maps the captured episode page")
        func successfulResponseMapsCapturedPage() async throws {
            let url = try requestURL(page: 3)
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(
                    .http(
                        statusCode: 200,
                        body: try FixtureLoader.data(named: "episode-page-1")
                    )
                ),
                for: url
            )

            let page = try await makeService().episodes(page: 3)

            #expect(page.items.first?.name == "Pilot")
            #expect(page.nextPage == 2)
            #expect(await StubURLProtocol.requestCount(for: url) == 1)
        }

        @Test("a no-match 404 remains an API error at the service boundary")
        func noMatch404RemainsAPIError() async throws {
            let url = try requestURL(page: 1)
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(
                    .http(
                        statusCode: 404,
                        body: try FixtureLoader.data(named: "episode-no-match-404")
                    )
                ),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeService().episodes(page: 1)
            }

            guard let error, case let .unacceptableStatus(statusCode) = error else {
                Issue.record("Expected an unacceptable-status error.")
                return
            }

            #expect(statusCode == 404)
        }

        @Test("a server failure remains an API error")
        func serverFailureRemainsAPIError() async throws {
            let url = try requestURL(page: 1)
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(
                    .http(
                        statusCode: 500,
                        body: try FixtureLoader.data(named: "episode-server-error-500")
                    )
                ),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeService().episodes(page: 1)
            }

            guard let error, case let .unacceptableStatus(statusCode) = error else {
                Issue.record("Expected an unacceptable-status error.")
                return
            }

            #expect(statusCode == 500)
        }

        @Test("a transport error retains its URL error code")
        func transportErrorRetainsURLErrorCode() async throws {
            let url = try requestURL(page: 1)
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(.failure(URLError(.notConnectedToInternet))),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeService().episodes(page: 1)
            }

            guard let error, case let .transport(urlError) = error else {
                Issue.record("Expected a transport error.")
                return
            }

            #expect(urlError.code == .notConnectedToInternet)
        }

        @Test("a malformed response is surfaced as a decoding error")
        func malformedResponseIsDecodingError() async throws {
            let url = try requestURL(page: 1)
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(
                    .http(
                        statusCode: 200,
                        body: try FixtureLoader.data(named: "episode-malformed")
                    )
                ),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeService().episodes(page: 1)
            }

            guard let error, case .decoding = error else {
                Issue.record("Expected a decoding error.")
                return
            }
        }

        @Test("cancelling a request preserves CancellationError")
        func cancellingRequestPreservesCancellationError() async throws {
            let url = try requestURL(page: 1)
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .gated(
                    .http(
                        statusCode: 200,
                        body: try FixtureLoader.data(named: "episode-page-1")
                    )
                ),
                for: url
            )

            let task = Task {
                try await makeService().episodes(page: 1)
            }

            await StubURLProtocol.waitForRequest(for: url)
            task.cancel()
            await StubURLProtocol.releaseResponse(for: url)

            await #expect(throws: CancellationError.self) {
                _ = try await task.value
            }
        }

        private func makeService() throws -> RemoteEpisodeService {
            RemoteEpisodeService(
                client: APIClient(
                    baseURL: try #require(URL(string: "https://example.com/api")),
                    session: StubURLProtocol.session()
                )
            )
        }

        private func requestURL(page: Int) throws -> URL {
            let baseURL = try #require(URL(string: "https://example.com/api"))
            let endpoint = Endpoint(
                path: "episode",
                queryItems: [URLQueryItem(name: "page", value: String(page))]
            )
            return try #require(endpoint.url(relativeTo: baseURL))
        }
    }
}
