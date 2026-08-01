import Foundation
import Testing
@testable import PaginationAndAsyncImages

extension NetworkBoundaryTests {
    @Suite("RemoteCharacterService")
    struct RemoteCharacterServiceTests {
    @Test("a successful response maps the captured page and uses the requested page")
    func successfulResponseMapsCapturedPage() async throws {
        let url = try requestURL(page: 3)
        await StubURLProtocol.reset()
        await StubURLProtocol.stub(
            .immediate(.http(statusCode: 200, body: try FixtureLoader.data(named: "character-page-1"))),
            for: url
        )

        let page = try await makeService().characters(page: 3)

        #expect(page.items.count == 20)
        #expect(page.items.first?.name == "Rick Sanchez")
        #expect(page.nextPage == 2)
        #expect(await StubURLProtocol.requestCount(for: url) == 1)
    }

    @Test("non-success status responses stay API errors", arguments: [404, 500])
    func nonSuccessStatusResponsesStayAPIErrors(statusCode: Int) async throws {
        let url = try requestURL(page: 1)
        await StubURLProtocol.reset()
        await StubURLProtocol.stub(
            .immediate(.http(statusCode: statusCode, body: Data())),
            for: url
        )

        let error = await #expect(throws: APIError.self) {
            _ = try await makeService().characters(page: 1)
        }

        guard let error, case let .unacceptableStatus(receivedStatusCode) = error else {
            Issue.record("Expected an unacceptable-status error.")
            return
        }

        #expect(receivedStatusCode == statusCode)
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
            _ = try await makeService().characters(page: 1)
        }

        guard let error, case let .transport(urlError) = error else {
            Issue.record("Expected a transport error.")
            return
        }

        #expect(urlError.code == .notConnectedToInternet)
    }

    @Test("malformed JSON is surfaced as a decoding error")
    func malformedJSONIsSurfacedAsDecodingError() async throws {
        let url = try requestURL(page: 1)
        await StubURLProtocol.reset()
        await StubURLProtocol.stub(
            .immediate(.http(statusCode: 200, body: Data("{".utf8))),
            for: url
        )

        let error = await #expect(throws: APIError.self) {
            _ = try await makeService().characters(page: 1)
        }

        guard let error, case .decoding = error else {
            Issue.record("Expected a decoding error.")
            return
        }
    }

    @Test("a missing cursor ends the feed")
    func missingCursorEndsTheFeed() async throws {
        let url = try requestURL(page: 1)
        await StubURLProtocol.reset()
        await StubURLProtocol.stub(
            .immediate(.http(statusCode: 200, body: try fixtureData(nextCursor: "null"))),
            for: url
        )

        let page = try await makeService().characters(page: 1)

        #expect(page.nextPage == nil)
    }

    @Test("an unparseable cursor is surfaced as a decoding error")
    func unparseableCursorIsSurfacedAsDecodingError() async throws {
        let url = try requestURL(page: 1)
        await StubURLProtocol.reset()
        await StubURLProtocol.stub(
            .immediate(
                .http(
                    statusCode: 200,
                    body: try fixtureData(nextCursor: "\"https://rickandmortyapi.com/api/character\"")
                )
            ),
            for: url
        )

        let error = await #expect(throws: APIError.self) {
            _ = try await makeService().characters(page: 1)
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
            .gated(.http(statusCode: 200, body: try FixtureLoader.data(named: "character-page-1"))),
            for: url
        )

        let task = Task {
            try await makeService().characters(page: 1)
        }

        await StubURLProtocol.waitForRequest(for: url)
        task.cancel()
        await StubURLProtocol.releaseResponse(for: url)

        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }

    private func makeService() throws -> RemoteCharacterService {
        RemoteCharacterService(
            client: APIClient(
                baseURL: try #require(URL(string: "https://example.com/api")),
                session: StubURLProtocol.session()
            )
        )
    }

    private func requestURL(page: Int) throws -> URL {
        let baseURL = try #require(URL(string: "https://example.com/api"))
        let endpoint = Endpoint(
            path: "character",
            queryItems: [URLQueryItem(name: "page", value: String(page))]
        )
        return try #require(endpoint.url(relativeTo: baseURL))
    }

    private func fixtureData(nextCursor: String) throws -> Data {
        let fixture = try FixtureLoader.data(named: "character-page-1")
        let source = String(decoding: fixture, as: UTF8.self)
        let originalCursor = "\"next\":\"https://rickandmortyapi.com/api/character?page=2\""
        let updatedSource = source.replacingOccurrences(
            of: originalCursor,
            with: "\"next\":\(nextCursor)"
        )
        return Data(updatedSource.utf8)
    }
    }
}
