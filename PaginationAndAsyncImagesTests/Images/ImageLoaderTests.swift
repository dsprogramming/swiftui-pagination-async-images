import Foundation
import Testing
import UIKit
@testable import PaginationAndAsyncImages

extension NetworkBoundaryTests {
    @Suite("ImageLoader")
    struct ImageLoaderTests {
        @Test("ten concurrent calls for one URL share one download and result")
        func concurrentCallsShareOneDownload() async throws {
            let url = try makeURL(path: "shared.png")
            let imageData = try makeImageData()
            await prepareStub(
                .gated(.http(statusCode: 200, body: imageData)),
                for: url
            )
            let loader = makeLoader()

            let tasks = (0..<10).map { _ in
                Task {
                    try await loader.image(for: url)
                }
            }

            await StubURLProtocol.waitForRequest(for: url)
            #expect(await StubURLProtocol.requestCount(for: url) == 1)
            await StubURLProtocol.releaseResponse(for: url)

            var images: [UIImage] = []
            for task in tasks {
                images.append(try await task.value)
            }

            let firstImage = try #require(images.first)
            #expect(images.allSatisfy { $0 === firstImage })
            #expect(await StubURLProtocol.requestCount(for: url) == 1)
        }

        @Test("a cache hit skips the network")
        func cacheHitSkipsNetwork() async throws {
            let url = try makeURL(path: "cached.png")
            await prepareStub(
                .immediate(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()

            let downloadedImage = try await loader.image(for: url)
            let cachedImage = try await loader.image(for: url)

            #expect(cachedImage === downloadedImage)
            #expect(loader.cachedImage(for: url) === downloadedImage)
            #expect(await StubURLProtocol.requestCount(for: url) == 1)
        }

        @Test("different URLs start independent downloads")
        func differentURLsStartIndependentDownloads() async throws {
            let firstURL = try makeURL(path: "first.png")
            let secondURL = try makeURL(path: "second.png")
            let response = StubURLProtocol.Response.http(
                statusCode: 200,
                body: try makeImageData()
            )
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(.gated(response), for: firstURL)
            await StubURLProtocol.stub(.gated(response), for: secondURL)
            let loader = makeLoader()

            let firstTask = Task {
                try await loader.image(for: firstURL)
            }
            let secondTask = Task {
                try await loader.image(for: secondURL)
            }

            await StubURLProtocol.waitForRequest(for: firstURL)
            await StubURLProtocol.waitForRequest(for: secondURL)
            #expect(await StubURLProtocol.requestCount(for: firstURL) == 1)
            #expect(await StubURLProtocol.requestCount(for: secondURL) == 1)

            await StubURLProtocol.releaseResponse(for: firstURL)
            await StubURLProtocol.releaseResponse(for: secondURL)
            _ = try await (firstTask.value, secondTask.value)
        }

        @Test("completion removes the in-flight entry")
        func completionRemovesInFlightEntry() async throws {
            let url = try makeURL(path: "completed.png")
            let cache = ImageMemoryCache()
            await prepareStub(
                .immediate(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader(cache: cache)

            _ = try await loader.image(for: url)
            cache[CacheKey(url)] = nil
            _ = try await loader.image(for: url)

            #expect(await StubURLProtocol.requestCount(for: url) == 2)
        }

        @Test("an HTTP failure is neither cached nor retained in flight")
        func HTTPFailureIsNotCachedOrRetained() async throws {
            let url = try makeURL(path: "server-error.png")
            let cache = ImageMemoryCache()
            await prepareStub(
                .immediate(.http(statusCode: 500, body: Data())),
                for: url
            )
            let loader = makeLoader(cache: cache)

            for _ in 0..<2 {
                let error = await #expect(throws: ImageLoadError.self) {
                    _ = try await loader.image(for: url)
                }

                guard let error, case .unacceptableStatus(500) = error else {
                    Issue.record("Expected a 500 unacceptable-status image error.")
                    return
                }
            }

            #expect(cache[CacheKey(url)] == nil)
            #expect(await StubURLProtocol.requestCount(for: url) == 2)
        }

        @Test("undecodable image data fails without entering the cache")
        func undecodableDataFailsWithoutCaching() async throws {
            let url = try makeURL(path: "invalid.png")
            let cache = ImageMemoryCache()
            await prepareStub(
                .immediate(.http(statusCode: 200, body: Data("not an image".utf8))),
                for: url
            )
            let loader = makeLoader(cache: cache)

            let error = await #expect(throws: ImageLoadError.self) {
                _ = try await loader.image(for: url)
            }

            guard let error, case .undecodable = error else {
                Issue.record("Expected an undecodable-image error.")
                return
            }
            #expect(cache[CacheKey(url)] == nil)
        }

        private func prepareStub(
            _ delivery: StubURLProtocol.Delivery,
            for url: URL
        ) async {
            await StubURLProtocol.reset()
            await StubURLProtocol.stub(delivery, for: url)
        }

        private func makeLoader(cache: ImageMemoryCache = ImageMemoryCache()) -> ImageLoader {
            ImageLoader(session: StubURLProtocol.session(), cache: cache)
        }

        private func makeURL(path: String) throws -> URL {
            try #require(URL(string: "https://example.com/images/\(path)"))
        }

        private func makeImageData() throws -> Data {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 24)).image { context in
                UIColor.systemTeal.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
            }
            return try #require(image.jpegData(compressionQuality: 1))
        }
    }
}
