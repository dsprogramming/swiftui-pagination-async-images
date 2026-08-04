import Foundation
import OSLog
import UIKit

/// Loads remote images through one shared task per cache key.
///
/// Each caller retains the shared task as an observer. Cancelling a caller releases its
/// observation, and the loader cancels the download only when the final observer leaves.
actor ImageLoader {
    private struct Entry {
        let id: UUID
        let task: Task<UIImage, any Error>
        var observers: Int
    }

    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "images"
    )

    private let session: URLSession
    private let cache: ImageMemoryCache
    private var inFlight: [CacheKey: Entry] = [:]

    init(
        session: URLSession = .shared,
        cache: ImageMemoryCache = ImageMemoryCache()
    ) {
        self.session = session
        self.cache = cache
    }

    /// Returns a cached image or observes the shared, caller-independent task for its URL.
    /// The shared task is deliberately unstructured so cancellation is governed by the
    /// entry's observer count rather than inherited from whichever caller arrived first.
    func image(for url: URL) async throws -> UIImage {
        let key = CacheKey(url)
        if let cachedImage = cache[key] {
            return cachedImage
        }

        let entry = retain(key: key, url: url)
        let image: UIImage
        do {
            image = try await withTaskCancellationHandler {
                try await entry.task.value
            } onCancel: {
                Task {
                    await self.release(key: key, id: entry.id)
                }
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        }

        try Task.checkCancellation()
        return image
    }

    nonisolated func cachedImage(for url: URL) -> UIImage? {
        cache[CacheKey(url)]
    }

    /// Creating the task before inserting its entry is safe because this actor-isolated
    /// method has no suspension point where the task's completion could interleave.
    private func retain(key: CacheKey, url: URL) -> Entry {
        if var entry = inFlight[key] {
            entry.observers += 1
            inFlight[key] = entry
            return entry
        }

        let id = UUID()
        let task = Task(priority: .utility) { [session] in
            do {
                let image = try await Self.download(url, session: session)
                self.complete(key: key, id: id, image: image)
                return image
            } catch {
                self.discard(key: key, id: id)
                throw error
            }
        }
        let entry = Entry(id: id, task: task, observers: 1)
        inFlight[key] = entry
        return entry
    }

    /// Removal and cancellation intentionally share one actor-isolated operation so a
    /// new observer can never retain a task after it has been selected for cancellation.
    private func release(key: CacheKey, id: UUID) {
        guard var entry = inFlight[key], entry.id == id else {
            return
        }

        entry.observers -= 1
        guard entry.observers == 0 else {
            inFlight[key] = entry
            return
        }

        inFlight[key] = nil
        entry.task.cancel()
    }

    private func complete(key: CacheKey, id: UUID, image: UIImage) {
        guard inFlight[key]?.id == id else {
            Self.logger.error("An image download finished after its last observer left.")
            return
        }

        cache[key] = image
        inFlight[key] = nil
    }

    private func discard(key: CacheKey, id: UUID) {
        guard inFlight[key]?.id == id else {
            return
        }

        inFlight[key] = nil
    }

    /// Downloads and eagerly prepares the bitmap on the generic executor. Preparing here
    /// prevents UIKit from deferring image decoding to main-thread drawing during a scroll.
    /// Some upstream avatars are indexed PNG data mislabeled as JPEG; those are redrawn
    /// into a standard RGB bitmap before preparation, because UIKit cannot prepare them.
    nonisolated private static func download(
        _ url: URL,
        session: URLSession
    ) async throws -> UIImage {
        let (data, response) = try await session.data(from: url)
        try validate(response)
        try Task.checkCancellation()

        guard let decodedImage = UIImage(data: data) else {
            throw ImageLoadError.undecodable
        }

        if decodedImage.cgImage?.colorSpace?.model == .indexed {
            return redrawnRGBImage(from: decodedImage) ?? decodedImage
        }

        if let preparedImage = await decodedImage.byPreparingForDisplay() {
            return preparedImage
        }

        if let rgbImage = redrawnRGBImage(from: decodedImage) {
            return rgbImage
        }

        return decodedImage
    }

    /// Converts a decodable image with an unsupported source color space into a standard
    /// RGB bitmap, so it can be displayed without relying on UIKit's failed preparation.
    nonisolated static func redrawnRGBImage(from image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else {
            return nil
        }

        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else {
            return nil
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        guard let rgbBitmap = context.makeImage() else {
            return nil
        }

        return UIImage(
            cgImage: rgbBitmap,
            scale: image.scale,
            orientation: image.imageOrientation
        )
    }

    nonisolated private static func validate(_ response: URLResponse) throws {
        guard let response = response as? HTTPURLResponse else {
            throw ImageLoadError.invalidResponse
        }

        guard (200..<300).contains(response.statusCode) else {
            throw ImageLoadError.unacceptableStatus(response.statusCode)
        }
    }
}
