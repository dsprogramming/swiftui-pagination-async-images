---
# --- Required ------------------------------------------------------------------------
name: PaginationAndAsyncImages

# --- Optional ------------------------------------------------------------------------
display_name: Pagination & Async Images
bundle_id: com.dsprogramming.paginationandasyncimages
platform: ios
deployment_target: "18.0"
ui: swiftui
swift_version: "6.0"
devices: iphone,ipad
unit_tests: true
ui_tests: true
organization: DS Programming
output: ""
---


# Pagination & Async Images

A practice project for three things: paginating a list from a remote API, loading images
asynchronously in SwiftUI without `AsyncImage`, and writing an API layer on top of
`URLSession` with `async/await`.

The app shows an infinite list of characters from the public Rick and Morty API.
Each row has an avatar, name, species and status. Tapping a row opens a detail screen.

## API

Data source — [Rick and Morty API](https://rickandmortyapi.com). No auth, no API key,
GET requests over HTTPS only.

- Base: `https://rickandmortyapi.com/api`
- List: `GET /character?page={n}` — 20 items per page
- Response: `{ "info": { "count", "pages", "next", "prev" }, "results": [...] }`
- `info.next` — link to the next page, or `null` at the end of the feed
- Every item has an `image` field — a direct link to a JPEG avatar

## Screens

- **Character list** — a `List` with infinite scrolling.
  The next page is requested when the fifth-from-last row appears on screen.
  Loading indicator at the bottom of the list, pull-to-refresh,
  error row with a Retry button.
- **Character detail** — large image, name, species, gender, status,
  origin and current location.

## Data models

- `Character` — `id: Int`, `name: String`, `status: Status`, `species: String`,
  `gender: String`, `imageURL: URL`, `origin: Place`, `location: Place`.
- `Place` — `name: String`, `url: String`.
- `Status` — `alive`, `dead`, `unknown` (decoded from a string, case-insensitive).
- `Page<T>` — `items: [T]`, `nextPage: Int?`, `totalPages: Int`.

Response DTOs are kept separate from domain models: decoding maps into domain types, so
the API's `snake_case` never leaks into the rest of the app.

## What we're practising

### 1. API layer

- `protocol CharacterService: Sendable` with a single page-fetching method,
  so tests can substitute a fake implementation with no network.
- Building URLs with `URLComponents`, not string concatenation.
- HTTP status validation and typed errors (`APIError`: transport, status, decoding).
- `JSONDecoder` runs off the `MainActor` — decoding never blocks the UI.
- `Task.checkCancellation()` before decoding, to avoid work on a cancelled request.

### 2. Pagination

- A `@MainActor` `@Observable` view model holding `items`, `isLoading`, `hasMore`,
  `error` and the current cursor — a single source of truth.
- Repeated scroll triggers are gated by `!isLoading && hasMore`, with no timers
  and no debounce.
- `refresh()` cancels the in-flight request and bumps a generation counter;
  a response carrying a stale generation is discarded (cancellation is cooperative,
  so a request can still return data after `cancel()`).
- Priorities: `.utility` for loading the next page, `.userInitiated` for pull-to-refresh.

### 3. Async images without AsyncImage

- A custom `ImageLoader` actor, shared app-wide.
- `NSCache<NSString, UIImage>` for memory plus an inflight task dictionary keyed by a
  normalized URL, so two rows showing the same avatar never produce two network requests.
- The key is normalized once and used for both the cache and the inflight dictionary.
- Decoding via `byPreparingForDisplay()` off the main thread.
- A SwiftUI `RemoteImage` wrapper with a placeholder, cancellation in `.task(id:)`
  and a smooth fade-in.
- Cancelling at the cell level does not cancel the shared download:
  the bytes still land in the cache.

## v2 (out of scope for v1)

- **Tests.** Test targets are created up front (`unit_tests: true`, `ui_tests: true`)
  but left empty — the tests themselves come in v2. Planned coverage:
  pagination against a fake `CharacterService` (page sequencing, end of feed,
  discarding a stale response after `refresh()`), `ImageLoader` deduplication
  (N concurrent requests for the same URL → exactly one network call),
  cache key normalization.
- **Disk cache for images** — v1 is memory only.
- **Search and filters** — the API supports them (`?name=`, `?status=`),
  but that's a separate exercise.

## Constraints

- No third-party dependencies: SwiftUI, Foundation and the standard library only.
- No `AsyncImage` — that's the point of the exercise.
- No offline mode.
- Swift 6 strict concurrency enabled.
