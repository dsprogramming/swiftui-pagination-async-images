import Foundation
import Testing

@testable import PaginationAndAsyncImages

extension NetworkBoundaryTests {
    @Suite("APIClient")
    struct APIClientTests {
        @Test("a successful response decodes its payload")
        func successfulResponseDecodesPayload() async throws {
            let url = try requestURL(path: "success")
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(.http(statusCode: 200, body: Data(#"{"value":"ready"}"#.utf8))),
                for: url
            )

            let client = try makeClient()
            let payload: Payload = try await client.send(
                endpoint: Endpoint(path: "success"),
                as: Payload.self
            )

            #expect(payload.value == "ready")
            #expect(await StubURLProtocol.requestCount(for: url) == 1)
        }

        @Test("a 404 is an unacceptable status instead of an empty result")
        func notFoundIsAnUnacceptableStatus() async throws {
            let url = try requestURL(path: "not-found")
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(.http(statusCode: 404, body: Data())),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeClient().send(
                    endpoint: Endpoint(path: "not-found"),
                    as: Payload.self
                )
            }

            guard let error, case .unacceptableStatus(404) = error else {
                Issue.record("Expected a 404 unacceptable-status error.")
                return
            }
        }

        @Test("a transport failure preserves its URL error")
        func transportFailurePreservesURLError() async throws {
            let url = try requestURL(path: "offline")
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(.failure(URLError(.notConnectedToInternet))),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeClient().send(
                    endpoint: Endpoint(path: "offline"),
                    as: Payload.self
                )
            }

            guard let error, case .transport(let urlError) = error else {
                Issue.record("Expected a transport error.")
                return
            }

            #expect(urlError.code == .notConnectedToInternet)
        }

        @Test("malformed JSON is a decoding error")
        func malformedJSONIsADecodingError() async throws {
            let url = try requestURL(path: "invalid-json")
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(.http(statusCode: 200, body: Data("{".utf8))),
                for: url
            )

            let error = await #expect(throws: APIError.self) {
                _ = try await makeClient().send(
                    endpoint: Endpoint(path: "invalid-json"),
                    as: Payload.self
                )
            }

            guard let error, case .decoding = error else {
                Issue.record("Expected a decoding error.")
                return
            }
        }

        @Test("cancelling a gated request propagates CancellationError")
        func cancellingGatedRequestPropagatesCancellationError() async throws {
            let url = try requestURL(path: "cancelled")
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .gated(.http(statusCode: 200, body: Data(#"{"value":"ready"}"#.utf8))),
                for: url
            )

            let task = Task {
                try await makeClient().send(
                    endpoint: Endpoint(path: "cancelled"),
                    as: Payload.self
                )
            }

            await StubURLProtocol.waitForRequest(for: url)
            task.cancel()
            await StubURLProtocol.waitForStopLoadingCount(1, for: url)
            await StubURLProtocol.releaseResponse(for: url)

            await #expect(throws: CancellationError.self) {
                _ = try await task.value
            }

            #expect(await StubURLProtocol.stopLoadingCount(for: url) == 1)
        }

        @Test("the post-download cancellation checkpoint runs before decoding")
        func postDownloadCancellationCheckpointRunsBeforeDecoding() async throws {
            let url = try requestURL(path: "cancel-before-decode")
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(
                .immediate(.http(statusCode: 200, body: Data(#"{"value":"ready"}"#.utf8))),
                for: url
            )
            let client = APIClient(
                baseURL: try #require(URL(string: "https://example.com/api")),
                session: StubURLProtocol.session(),
                cancellationCheckpoint: {
                    throw CancellationError()
                }
            )

            await #expect(throws: CancellationError.self) {
                _ = try await client.send(
                    endpoint: Endpoint(path: "cancel-before-decode"),
                    as: MustNotDecodePayload.self
                )
            }

            #expect(await StubURLProtocol.requestCount(for: url) == 1)
        }

        private func makeClient() throws -> APIClient {
            APIClient(
                baseURL: try #require(URL(string: "https://example.com/api")),
                session: StubURLProtocol.session()
            )
        }

        private func requestURL(path: String) throws -> URL {
            let baseURL = try #require(URL(string: "https://example.com/api"))
            let endpoint = Endpoint(path: path)
            return try #require(endpoint.url(relativeTo: baseURL))
        }

        private struct Payload: Decodable, Sendable {
            let value: String
        }

        private struct MustNotDecodePayload: Decodable, Sendable {
            init(from _: any Decoder) throws {
                Issue.record("Decoding ran after the cancellation checkpoint threw.")
            }
        }
    }
}
