import Foundation
import UIKit

/// Loads and decodes remote images while sharing one unstructured download per cache key.
actor ImageLoader {
    private struct Entry {
        let id: UUID
        let task: Task<UIImage, any Error>
    }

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

    /// Returns a cached image or joins the shared, caller-independent task for its URL.
    /// The shared task is deliberately unstructured so one caller's cancellation cannot
    /// implicitly cancel work awaited by another caller.
    func image(for url: URL) async throws -> UIImage {
        let key = CacheKey(url)
        if let cachedImage = cache[key] {
            return cachedImage
        }

        return try await retain(key: key, url: url).task.value
    }

    nonisolated func cachedImage(for url: URL) -> UIImage? {
        cache[CacheKey(url)]
    }

    /// Creating the task before inserting its entry is safe because this actor-isolated
    /// method has no suspension point where the task's completion could interleave.
    private func retain(key: CacheKey, url: URL) -> Entry {
        if let entry = inFlight[key] {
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
        let entry = Entry(id: id, task: task)
        inFlight[key] = entry
        return entry
    }

    private func complete(key: CacheKey, id: UUID, image: UIImage) {
        cache[key] = image
        guard inFlight[key]?.id == id else {
            return
        }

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
    nonisolated private static func download(
        _ url: URL,
        session: URLSession
    ) async throws -> UIImage {
        let (data, response) = try await session.data(from: url)
        try validate(response)
        try Task.checkCancellation()

        guard let image = await UIImage(data: data)?.byPreparingForDisplay() else {
            throw ImageLoadError.undecodable
        }

        return image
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
