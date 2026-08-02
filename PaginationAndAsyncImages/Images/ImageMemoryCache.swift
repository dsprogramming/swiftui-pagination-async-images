import UIKit

/// A thread-safe, memory-only cache with explicit bounds and memory-pressure eviction.
final class ImageMemoryCache: NSObject, @unchecked Sendable {
    private static let configuredCountLimit = 100
    private static let configuredTotalCostLimit = 100 * 1024 * 1024

    private let cache: NSCache<CacheKeyBox, UIImage>

    override init() {
        let cache = NSCache<CacheKeyBox, UIImage>()
        cache.countLimit = Self.configuredCountLimit
        cache.totalCostLimit = Self.configuredTotalCostLimit
        self.cache = cache
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
    }

    subscript(key: CacheKey) -> UIImage? {
        get {
            cache.object(forKey: CacheKeyBox(key))
        }
        set {
            let boxedKey = CacheKeyBox(key)
            if let newValue {
                cache.setObject(newValue, forKey: boxedKey, cost: Self.cost(of: newValue))
            } else {
                cache.removeObject(forKey: boxedKey)
            }
        }
    }

    var countLimit: Int {
        cache.countLimit
    }

    var totalCostLimit: Int {
        cache.totalCostLimit
    }

    static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else {
            return 0
        }

        return cgImage.bytesPerRow * cgImage.height
    }

    /// Selector-based observers are automatically unregistered when this cache deallocates.
    @objc private func handleMemoryWarning() {
        cache.removeAllObjects()
    }
}

private final class CacheKeyBox: NSObject {
    private let key: CacheKey

    init(_ key: CacheKey) {
        self.key = key
    }

    override var hash: Int {
        key.hashValue
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? CacheKeyBox else {
            return false
        }

        return key == other.key
    }
}
