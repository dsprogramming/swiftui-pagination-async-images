import UIKit
import Testing
@testable import PaginationAndAsyncImages

extension NetworkBoundaryTests {
    @Suite("ImageMemoryCache")
    struct ImageMemoryCacheTests {
        @Test("a stored image can be read using the same cache key")
        func storedImageCanBeRead() throws {
            let cache = ImageMemoryCache()
            let key = try makeKey()
            let image = makeImage()

            cache[key] = image

            #expect(cache[key] === image)
        }

        @Test("the cache cost is the decoded image size")
        func cacheCostIsDecodedImageSize() throws {
            let image = makeImage()
            let cgImage = try #require(image.cgImage)

            #expect(ImageMemoryCache.cost(of: image) == cgImage.bytesPerRow * cgImage.height)
        }

        @Test("a memory warning empties the cache")
        func memoryWarningEmptiesCache() throws {
            let cache = ImageMemoryCache()
            let key = try makeKey()
            cache[key] = makeImage()

            NotificationCenter.default.post(
                name: UIApplication.didReceiveMemoryWarningNotification,
                object: nil
            )

            #expect(cache[key] == nil)
        }

        @Test("the cache has explicit count and decoded-byte limits")
        func cacheHasExplicitLimits() {
            let cache = ImageMemoryCache()

            #expect(cache.countLimit == 100)
            #expect(cache.totalCostLimit == 100 * 1024 * 1024)
        }

        private func makeKey() throws -> CacheKey {
            CacheKey(try #require(URL(string: "https://example.com/avatar.png")))
        }

        private func makeImage() -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 4, height: 3)).image { context in
                UIColor.systemTeal.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 4, height: 3))
            }
        }
    }
}
