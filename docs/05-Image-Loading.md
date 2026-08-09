# Asynchronous image loading

No `AsyncImage` ([ADR-03](03-Architecture.md#adr-03--no-asyncimage-no-third-party-libraries)).
One shared loader, a bounded memory cache, request deduplication, and reference-counted cancellation.

This is the hardest part of the project, and [section 4](#4-reference-counted-cancellation) is the hardest part of it.

## 1. The pieces

```
RemoteImage (SwiftUI)  ──▶  ImageLoader (actor)  ──▶  ImageMemoryCache (Sendable)
                                     │
                                     └──▶ URLSession
```

| Type | Isolation | Owns |
|---|---|---|
| `CacheKey` | value type | the normalised form of a URL |
| `ImageMemoryCache` | `Sendable` final class | an `NSCache`, its limits, and memory-pressure handling |
| `ImageLoader` | `actor` | the in-flight table and its observer counts |
| `RemoteImage` | `View` | one URL's display phase |

`ImageMemoryCache` is **not** an actor.
`NSCache` is already thread-safe, so wrapping it would buy no invariant and cost a hop on every lookup.
More importantly, staying non-isolated is what lets `RemoteImage` peek at the cache synchronously — see [section 6](#6-remoteimage).

## 2. `CacheKey`

The key is computed **once** per URL and used for both the cache and the in-flight table ([BR-10](01-Specification.md#4-behaviour-rules)).
Two different keys for the same image would mean the deduplication silently stops working, and nothing would look broken.

Normalisation rules:

| Rule | Why |
|---|---|
| Lowercase the scheme and host | case-insensitive per RFC 3986; `HTTPS://Rick…` and `https://rick…` are the same resource |
| Leave the **path** case alone | paths *are* case-sensitive; lowercasing them would collide distinct images |
| Drop the fragment | never sent to the server, so it cannot change the response |
| Drop a default port (`:443` for https, `:80` for http) | same resource, different spelling |
| Sort query items by name | `?a=1&b=2` and `?b=2&a=1` are one request |
| Leave a trailing slash alone | path-significant |

`CacheKey` is a `Hashable, Sendable` struct wrapping the resulting string, not a bare `String`.
A bare string would be assignable from any string in the codebase; a distinct type makes "this came out of the normaliser" a compile-time fact.

Normalisation is a pure function of a `URL`, which is why its test table in [06-Testing](06-Testing.md#6-image-loading-test-cases) is the cheapest set of tests in the project.

## 3. The memory cache

```swift
countLimit     = 100
totalCostLimit = 100 * 1024 * 1024      // 100 MB
cost           = decoded byte count
```

**Where the numbers come from.** The avatars this API serves are 300 × 300 JPEGs. Decoded to 4 bytes per pixel that is ~360 KB each, so `countLimit = 100` binds first at roughly 36 MB of real memory. `totalCostLimit` is the backstop for the detail screen's larger renderings and for the day the API starts serving bigger images — the count limit alone would then let the cache grow to something absurd.

Both limits exist because either alone is wrong. A count limit ignores image size; a cost limit ignores that a hundred cache entries is already more than a scrolling list can use.

Cost is the decoded size, not the downloaded size:

```swift
private func cost(of image: UIImage) -> Int {
    guard let cgImage = image.cgImage else { return 0 }
    return cgImage.bytesPerRow * cgImage.height
}
```

The JPEG on the wire is ~20 KB; the bitmap in memory is ~360 KB. Charging the cache the compressed size would understate real usage by nearly twenty times.

**Memory pressure.** The cache subscribes to `UIApplication.didReceiveMemoryWarningNotification` and calls `removeAllObjects()` ([BR-12](01-Specification.md#4-behaviour-rules)).
`NSCache` already evicts under pressure on its own, so this is partly belt-and-braces — but it is also the only version of the behaviour that can be *tested*, by posting the notification and asserting the cache is empty. See [ADR-09](03-Architecture.md#adr-09--memory-only-image-cache-with-explicit-bounds).

**No disk layer.** [Out of scope for the current version](01-Specification.md#6-explicitly-out-of-scope-for-the-current-version). The consequence is worth stating: nothing survives a cold launch, and after [ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation) nothing survives a fast scroll past a row either.

## 4. Reference-counted cancellation

[BR-11](01-Specification.md#4-behaviour-rules): a shared download is cancelled only when its **last** observer goes away.

### The table

```swift
private struct Entry {
    let id: UUID                        // identity, so teardown cannot hit a newer entry
    let task: Task<UIImage, Error>
    var observers: Int
}

private var inflight: [CacheKey: Entry] = [:]
```

The `id` is not decoration. It exists for one specific race, described at the end of this section.

### The public call

```swift
func image(for url: URL) async throws -> UIImage {
    let key = CacheKey(url)
    if let cached = cache[key] { return cached }

    let (id, task) = retain(key: key, url: url)

    let image: UIImage
    do {
        image = try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            Task { await self.release(key: key, id: id) }
        }
    } catch is CancellationError {
        throw CancellationError()
    } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
        throw CancellationError()
    }

    try Task.checkCancellation()
    return image
}
```

`onCancel` is a synchronous, non-isolated `@Sendable` closure, so it cannot touch actor state directly — hence the unstructured `Task` to hop back in.
This is the standard shape and it is unavoidable, not a shortcut.

`URLSession` can report cancellation as either `CancellationError` or
`URLError.cancelled`, including when a custom `URLProtocol` is installed. The second
`catch` normalises that transport spelling only when the caller task is actually
cancelled, preserving `CancellationError` as control flow for the view.

The `Task.checkCancellation()` **after** the await is there for a case that is easy to miss: if a caller is cancelled while another observer keeps the download alive, this caller's `await task.value` does not throw — it simply resumes late, when the shared task finishes. Without the explicit check, a view that was torn down thirty seconds ago would resolve with an image. The caller stays suspended until then either way, which costs one continuation and nothing else.

### Retain

```swift
private func retain(key: CacheKey, url: URL) -> (UUID, Task<UIImage, Error>) {
    if var entry = inflight[key] {
        entry.observers += 1
        inflight[key] = entry
        return (entry.id, entry.task)
    }

    let id = UUID()
    let task = Task(priority: .utility) { [session] in
        do {
            let image = try await Self.download(url, session: session)
            await self.complete(key: key, id: id, image: image)
            return image
        } catch {
            await self.discard(key: key, id: id)
            throw error
        }
    }
    inflight[key] = Entry(id: id, task: task, observers: 1)
    return (id, task)
}
```

The shared task is **unstructured** on purpose: it must outlive the caller that happened to start it, so that observer #1 disappearing while observer #2 waits does not implicitly cancel the download.
A child task would inherit the first caller's cancellation, which is exactly the behaviour being replaced.

The insert happens *after* `Task { }` is created, which looks racy and is not.
`retain` is actor-isolated and has no suspension point between creating the task and inserting the entry, so the task's `await self.complete(...)` cannot interleave — actor reentrancy only happens at suspensions.
Worth a docstring in the code, because the next reader will reach for a "fix" here.

### Release, complete, discard

```swift
private func release(key: CacheKey, id: UUID) {
    guard var entry = inflight[key], entry.id == id else { return }

    entry.observers -= 1
    guard entry.observers == 0 else {
        inflight[key] = entry
        return
    }

    inflight[key] = nil        // removal and cancellation, one isolated step
    entry.task.cancel()
}

private func complete(key: CacheKey, id: UUID, image: UIImage) {
    guard inflight[key]?.id == id else {
        logger.error("An image download finished after its last observer left.")
        return
    }
    cache[key] = image
    inflight[key] = nil
}

private func discard(key: CacheKey, id: UUID) {
    guard inflight[key]?.id == id else { return }
    inflight[key] = nil
}
```

Two correctness conditions, both from [ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation):

**Removal and cancellation happen in one isolated step.** There is no `await` between `inflight[key] = nil` and `entry.task.cancel()`, so no new observer can join an entry that is on its way out. A `retain` arriving afterwards finds an empty slot and starts a fresh download — which is correct, if slightly wasteful, and is the only outcome that is not a bug.

**The identity check is what makes that safe.** Consider: the last observer of download A releases, A is cancelled and removed. Before A's task body notices, a new observer arrives and `retain` files download B under the same key. A's body then finishes throwing `CancellationError` and calls `discard(key:id:)`. Without `entry.id == id`, that call would delete B — and B's observer would wait forever on a task nobody is tracking, while every subsequent request started yet another download.

`complete` performs the same identity check before writing to the cache. A download that
ignores cancellation must neither remove a newer entry nor populate the cache after its
last observer has gone.

That race is not exotic. It is one scroll flick.

### Note on the log line

[03-Architecture, section 8](03-Architecture.md#8-engineering-quality-standards) requires logging a download that finishes after its last observer left.
Under this design that should never happen — the download is cancelled instead. The log line is therefore an assertion in disguise: if it ever fires, the reference counting is wrong.

## 5. Download and decode

```swift
nonisolated private static func download(_ url: URL, session: URLSession) async throws -> UIImage {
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
    return redrawnRGBImage(from: decodedImage) ?? decodedImage
}
```

`ImageLoadError` distinguishes a non-HTTP response, an unacceptable HTTP status (retaining
its status code), and bytes that cannot be decoded as an image. Transport errors propagate
unchanged from `URLSession`; the public call normalises URLSession's two cancellation
spellings to `CancellationError` as described in [section 4](#the-public-call).

`byPreparingForDisplay()` forces the decode **now**, off the main thread.
Without it, `UIImage(data:)` keeps the compressed bytes and decodes lazily at draw time — on the main thread, during a scroll, for every row. That is the single most common cause of stutter in a list of remote images, and it looks like a rendering problem rather than a threading one.
Some upstream avatars contain indexed PNG data despite a JPEG-looking URL. UIKit cannot
prepare that color space, so the loader redraws it into a standard RGB bitmap first.
For any other preparation failure, the same redraw is attempted and the already
decodable image is the safe final fallback; only bytes that `UIImage` cannot decode are
reported as `.undecodable`.

The whole function is `nonisolated static`, so it does not run on the actor.
Holding actor isolation across a multi-second download would serialise every other call into `ImageLoader` behind it, and the actor exists to protect a dictionary, not to be a queue.

`Task.checkCancellation()` sits between the download and the decode, for the same reason as in [the API pipeline](02-API-Contract.md#9-request-pipeline): it is the point where meaningful work is still ahead.

## 6. `RemoteImage`

```swift
struct RemoteImage: View {
    let url: URL

    @Environment(\.imageLoader) private var loader
    @State private var phase: Phase = .loading

    private enum Phase: Equatable {
        case loading
        case loaded(UIImage, animated: Bool)
        case failed
    }

    var body: some View {
        content
            .animation(.easeIn(duration: 0.2), value: phase)
            .task(id: url) { await load() }
    }

    private func load() async {
        if let cached = loader.cachedImage(for: url) {
            phase = .loaded(cached, animated: false)
            return
        }
        phase = .loading
        do {
            phase = .loaded(try await loader.image(for: url), animated: true)
        } catch is CancellationError {
            // The row was reused or the view went away. Not a failure; show nothing.
        } catch {
            phase = .failed
        }
    }
}
```

**`.task(id: url)` is the whole cancellation story on this side.** It cancels the previous task when `url` changes — which is what happens when `List` reuses a row — and when the view disappears. That cancellation is what fires `onCancel` in `image(for:)` and releases the observer.

**The synchronous cache peek exists to stop the fade from flickering.** Without it, every already-cached image would still take one async hop, so every row would render a placeholder for a frame and then fade in — on every single scroll, in both directions. The `animated: false` on the cached path is why `ImageMemoryCache` is not an actor ([section 1](#1-the-pieces)): a synchronous peek is only possible against something that is not actor-isolated.

**`CancellationError` is swallowed and leaves the phase alone.** Setting `.failed` on cancellation would put broken-image icons across the list every time the user scrolls quickly, which is the visible symptom of treating cancellation as an error.

**The placeholder is a fixed-size shape, not a `ProgressView`.** A hundred spinners animating off-screen is real CPU, and a shape gives the row a stable height so the list does not reflow as images arrive.

## 7. What this costs, stated once

[ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation) is a deliberate trade against `docs/spec.md`, and this is the honest accounting:

- Scrolling quickly past a row throws away a download that may have been 95% complete.
- Scrolling back re-downloads it from zero.
- On a slow connection, a user flicking through the list can start and abandon the same image several times.
- The memory cache absorbs none of that, because a cancelled download writes nothing.

The design being practised is worth the cost here.
In a shipping app it usually would not be, and the alternative — detach the download from the caller entirely and let the bytes land in the cache — is two lines shorter and behaves better.
That alternative is what `spec.md` originally specified, and it is a one-line change to `release` if this ever stops being a learning project: delete the `entry.task.cancel()`.
