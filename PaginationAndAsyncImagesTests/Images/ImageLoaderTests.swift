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

        @Test("the last observer cancelling stops the download without caching it")
        func lastObserverCancellationStopsDownloadWithoutCaching() async throws {
            let url = try makeURL(path: "last-observer.png")
            let cache = ImageMemoryCache()
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader(cache: cache)
            let task = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            task.cancel()
            await StubURLProtocol.waitForStopLoadingCount(1, for: url)

            await #expect(throws: CancellationError.self) {
                _ = try await task.value
            }
            #expect(await StubURLProtocol.stopLoadingCount(for: url) == 1)
            #expect(cache[CacheKey(url)] == nil)
        }

        @Test("one of two observers cancelling keeps the shared download alive")
        func oneOfTwoObserversCancellingKeepsDownloadAlive() async throws {
            let url = try makeURL(path: "one-of-two.png")
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()
            let cancelledTask = Task {
                try await loader.image(for: url)
            }
            let survivingTask = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            cancelledTask.cancel()
            await StubURLProtocol.releaseResponse(for: url)

            _ = try await survivingTask.value
            await #expect(throws: CancellationError.self) {
                _ = try await cancelledTask.value
            }
            #expect(await StubURLProtocol.requestCount(for: url) == 1)
            #expect(await StubURLProtocol.stopLoadingCount(for: url) == 0)
        }

        @Test("both observers cancelling stops the shared download exactly once")
        func bothObserversCancellingStopsDownloadOnce() async throws {
            let url = try makeURL(path: "both-observers.png")
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()
            let firstTask = Task {
                try await loader.image(for: url)
            }
            let secondTask = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            firstTask.cancel()
            secondTask.cancel()
            await StubURLProtocol.waitForStopLoadingCount(1, for: url)

            await #expect(throws: CancellationError.self) {
                _ = try await firstTask.value
            }
            await #expect(throws: CancellationError.self) {
                _ = try await secondTask.value
            }
            #expect(await StubURLProtocol.stopLoadingCount(for: url) == 1)
        }

        @Test("cancelling the last observer removes the in-flight entry")
        func cancellationRemovesInFlightEntry() async throws {
            let url = try makeURL(path: "removed-on-cancel.png")
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()
            let cancelledTask = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            cancelledTask.cancel()
            await StubURLProtocol.waitForStopLoadingCount(1, for: url)
            await #expect(throws: CancellationError.self) {
                _ = try await cancelledTask.value
            }

            let replacementTask = Task {
                try await loader.image(for: url)
            }
            await StubURLProtocol.waitForRequestCount(2, for: url)
            await StubURLProtocol.releaseResponse(for: url)

            _ = try await replacementTask.value
            #expect(await StubURLProtocol.requestCount(for: url) == 2)
        }

        @Test("a new observer after teardown starts a fresh download")
        func newObserverAfterTeardownStartsFreshDownload() async throws {
            let url = try makeURL(path: "fresh-after-teardown.png")
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()
            let cancelledTask = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            cancelledTask.cancel()
            await StubURLProtocol.waitForStopLoadingCount(1, for: url)

            let freshTask = Task {
                try await loader.image(for: url)
            }
            await StubURLProtocol.waitForRequestCount(2, for: url)
            await StubURLProtocol.releaseResponse(for: url)

            _ = try await freshTask.value
            await #expect(throws: CancellationError.self) {
                _ = try await cancelledTask.value
            }
            #expect(await StubURLProtocol.requestCount(for: url) == 2)
        }

        @Test("stale teardown cannot remove a newer in-flight entry")
        func staleTeardownCannotRemoveNewerEntry() async throws {
            let url = try makeURL(path: "identity-guard.png")
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()
            let staleTask = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            staleTask.cancel()
            await StubURLProtocol.waitForStopLoadingCount(1, for: url)

            let currentTask = Task {
                try await loader.image(for: url)
            }
            await StubURLProtocol.waitForRequestCount(2, for: url)
            await #expect(throws: CancellationError.self) {
                _ = try await staleTask.value
            }
            await StubURLProtocol.releaseResponse(for: url)

            _ = try await currentTask.value
            #expect(await StubURLProtocol.requestCount(for: url) == 2)
        }

        @Test("a cancelled caller throws even when another observer completes the download")
        func cancelledCallerThrowsWhileSharedDownloadCompletes() async throws {
            let url = try makeURL(path: "cancelled-caller.png")
            await prepareStub(
                .gated(.http(statusCode: 200, body: try makeImageData())),
                for: url
            )
            let loader = makeLoader()
            let cancelledTask = Task {
                try await loader.image(for: url)
            }
            let survivingTask = Task {
                try await loader.image(for: url)
            }

            await StubURLProtocol.waitForRequest(for: url)
            cancelledTask.cancel()
            await StubURLProtocol.releaseResponse(for: url)

            _ = try await survivingTask.value
            await #expect(throws: CancellationError.self) {
                _ = try await cancelledTask.value
            }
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

        @Test("an indexed-color image is redrawn into an RGB bitmap")
        func indexedColorImageIsRedrawnIntoRGBBitmap() throws {
            let source = try #require(UIImage(data: try indexedColorPNGData()))
            let sourceColorSpace = try #require(source.cgImage?.colorSpace)
            let normalized = try #require(ImageLoader.redrawnRGBImage(from: source))
            let normalizedColorSpace = try #require(normalized.cgImage?.colorSpace)

            #expect(sourceColorSpace.model == .indexed)
            #expect(normalizedColorSpace.model == .rgb)
        }

        @Test("an indexed-color PNG response loads successfully")
        func indexedColorPNGResponseLoadsSuccessfully() async throws {
            let url = try makeURL(path: "indexed.png")
            await prepareStub(
                .immediate(
                    .http(
                        statusCode: 200,
                        body: try indexedColorPNGData()
                    )
                ),
                for: url
            )
            let loader = makeLoader()

            let image = try await loader.image(for: url)
            let colorSpace = try #require(image.cgImage?.colorSpace)

            #expect(colorSpace.model == .rgb)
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

        private func indexedColorPNGData() throws -> Data {
            try #require(
                Data(
                    base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAMAAAAoyzS7AAAAA1BMVEUAgP+x+0ocAAAACklEQVR4nGNgAAAAAgABSK+kcQAAAABJRU5ErkJggg=="
                )
            )
        }
    }
}
