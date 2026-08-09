# API contract

This document is what `01-Specification.md` would have called a domain model, if there were a domain.
There is not: the remote-facing app model is six value types with no invariants or
consistency boundaries — `Character`, `Place`, `Status`, `CharacterStatusFilter`,
`Episode`, and `Page<T>`.
What it does own is a contract with a remote service, and the interesting decisions all live at that boundary.

## 1. Source

[Rick and Morty API](https://rickandmortyapi.com).
No authentication, no API key, `GET` over HTTPS only.
No documented rate limit, which is not a reason to be careless: [BR-10](01-Specification.md#4-behaviour-rules) exists partly so the app never issues the same request twice.

| | |
|---|---|
| Base | `https://rickandmortyapi.com/api` |
| Character list | `GET /character?page={n}`, with optional `status` set to `alive`, `dead`, or `unknown`; `n` is 1-based |
| Episode list | `GET /episode?page={n}`; `n` is 1-based |
| Page size | 20, decided by the server ([BR-1](01-Specification.md#4-behaviour-rules)) |

**The response shapes below are written from the published API and are verified against checked-in real response captures.**
The captures become test fixtures, checked into the test target, and every decoding test runs against them.
A contract described only in prose is a contract nobody has checked.

## 2. Response envelope

```json
{
  "info": { "count": 826, "pages": 42, "next": "https://rickandmortyapi.com/api/character?page=2", "prev": null },
  "results": [ { "id": 1, "name": "Rick Sanchez", "…": "…" } ]
}
```

`info.next` is a fully-qualified URL string, or `null` on the last page.
`info.prev` is not used and is not decoded.

### Requesting a page beyond the end

The API answers `404` with `{"error": "There is nothing here"}`, not an empty `results` array.

The app should never see this, because it follows the cursor and stops when it is `nil` ([BR-4](01-Specification.md#4-behaviour-rules)).
Therefore a `404` on a page request is treated as an ordinary `unacceptableStatus` error and surfaced to the user — **not** silently reinterpreted as the end of the feed.
Swallowing it would turn a cursor bug into an invisible truncated list, which is the worst possible failure mode for a paginated feed.

The one presentation-layer exception is a `404` for page 1 of a selected character
query: because the API makes no distinction between an unmatched query and an
out-of-range page, that context represents an intentional no-results state. The
service still exposes the HTTP response as `APIError.unacceptableStatus`; the view
model makes the user-visible interpretation ([ADR-23](03-Architecture.md#adr-23--a-filtered-first-page-404-means-no-results)).

## 3. The cursor: `info.next` becomes `nextPage: Int?`

The service does not carry the next-page URL around as an opaque string.
It parses the `page` query item out of `info.next` and exposes an `Int?`.

**Why.** Three reasons, in order of weight.
[BR-6](01-Specification.md#4-behaviour-rules) requires retry to re-request *the page that failed*, and a retry needs a page number, not a link that was never received.
`Page<T>` stays transport-agnostic, so a fake service in tests constructs pages without inventing URLs.
And a page number is legible in a test failure in a way a URL is not.

**Cost.** The app now depends on the shape of the next link, not just its presence.
If the API ever changed the parameter name, `nextPage` would silently become `nil` and the feed would end early.

**Guard.** Parsing is its own tested function, not an inline expression, and the "cursor is absent" and "cursor is unparseable" cases are distinguished: an unparseable `info.next` is a **decoding error**, never a `nil` cursor.
That single distinction is what converts a silent truncation into a visible failure.

Recorded as [ADR-05](03-Architecture.md#adr-05--the-cursor-is-an-int-not-a-url).

## 4. DTOs and models

Wire types and app types are separate, and the mapping happens in exactly one place: the service.

```
CharacterPageDTO ──┐
  InfoDTO          ├── map ──▶ Page<Character>
  CharacterDTO ────┘
    PlaceDTO
```

| DTO field | Model | Why it changes |
|---|---|---|
| `id: Int` | `id: Int` | unchanged; `Character` is `Identifiable` on it |
| `name: String` | `name: String` | unchanged |
| `status: String` | `status: Status` | a string with three known values is an enum ([section 5](#5-status-decoding)) |
| `species: String` | `species: String` | unchanged |
| `gender: String` | `gender: String` | free text upstream; stays a string, deliberately not an enum |
| `image: String` | `imageURL: URL` | a URL is a URL; failing to parse it is a decoding error, not a runtime surprise in a view |
| `origin: PlaceDTO` | `origin: Place` | nested type, same shape |
| `location: PlaceDTO` | `location: Place` | nested type, same shape |
| `type`, `episode`, `url`, `created` | — | not modelled ([out of scope](01-Specification.md#6-explicitly-out-of-scope-for-the-current-version)) |

`Place` keeps `url` as a **`String`**, not a `URL`.
The API returns `""` for the location of an unknown origin, and an empty string is not a URL.
Modelling it as `URL?` would be defensible; modelling it as `URL` would make a perfectly normal record fail to decode.
Since nothing in v1 navigates to a location, `String` is the honest type.

> `docs/spec.md` motivates the DTO split by saying it stops the API's `snake_case` from leaking.
> That reason does not apply: this API has no `snake_case` fields.
> The split earns its place for the other reasons in this table — `String` → `URL`, `String` → `Status`, and dropping four unused fields — and those are the reasons the code should give.

### Episodes

```
EpisodePageDTO ──┐
  InfoDTO        ├── map ──▶ Page<Episode>
  EpisodeDTO ────┘
```

| DTO field | Model | Why it changes |
|---|---|---|
| `id: Int` | `id: Int` | unchanged; `Episode` is `Identifiable` on it |
| `name: String` | `name: String` | unchanged |
| `episode: String` | `episodeCode: String` | a clearer app-facing name for values such as `S01E01` |
| `air_date: String` | `airDate: String` | the initial list displays the server's human-readable value without sorting or filtering on it |
| `characters: [String]` | — | kept inside `Episodes/Service/`; the initial list neither shows nor fetches episode characters |
| `url`, `created` | — | not needed by the initial episode list |

Episode and Character pages use the same `info.next` mapping described in [section 3](#3-the-cursor-infonext-becomes-nextpage-int). A `404` stays an `APIError.unacceptableStatus` at the service boundary; unlike queried Characters, the current Episodes screen has no presentation-layer no-results interpretation.

## 5. `Status` decoding

`Status` is `alive`, `dead`, `unknown`.

Decoding is **case-insensitive** and **never throws**: any unrecognised value maps to `.unknown`.

This is the one place where leniency is correct.
A strict enum means that the day the API adds a fourth status, one row's value breaks the decode of the entire page, and the user loses twenty characters because one of them changed state.
The failure is wildly out of proportion to the cause.
`gender` is left as a free string for the same reason, one step further: its value set is genuinely open.

`Status` is therefore the only type in the app that absorbs an unknown value instead of reporting it.
It is worth a docstring saying so, because the next person will otherwise "fix" it into a throwing decoder.

## 6. `Page<T>`

```swift
struct Page<T: Sendable>: Sendable {
    let items: [T]
    let nextPage: Int?
    let totalPages: Int
}
```

`nextPage == nil` is the single, authoritative end-of-feed signal ([BR-4](01-Specification.md#4-behaviour-rules)).
`totalPages` preserves the remote envelope for diagnostics and tests; **no display or
pagination logic branches on it**.
Deriving "is there more" from `currentPage < totalPages` would be a second source of truth for the same fact, and two sources of truth disagree eventually.

## 7. The service protocols

```swift
protocol CharacterService: Sendable {
    func characters(
        page: Int,
        filteredBy filter: CharacterStatusFilter,
        matching name: String?
    ) async throws -> Page<Character>
}
```

One method. `CharacterStatusFilter.all` omits `status`; the other cases send their
lowercase API values. A non-empty name adds the API's `name` query parameter. The
parameters compose, so each status/name combination owns a distinct server-paginated
feed rather than filtering previously loaded local pages.
It is a `protocol` for exactly one reason: so the tests above the network can substitute a fake ([06-Testing, section 2](06-Testing.md#2-the-two-seams)).
It is `Sendable` and `nonisolated` so that nothing about it drags work onto the main actor.

The recoverable failures are the finite `APIError` set, and the view model handles that
set exhaustively, with no `default` branch — so adding a case becomes a compile error at
every site that must decide what to show. The method itself uses untyped `throws` because
it must also preserve `CancellationError`; cancellation is control flow, not an API
failure. This is recorded in [ADR-16](03-Architecture.md#adr-16--character-service-preserves-cancellation).

```swift
protocol EpisodeService: Sendable {
    func episodes(page: Int) async throws -> Page<Episode>
}
```

The episode seam follows the same cancellation and `APIError` contract. It has no filter parameter because Episode filtering is explicitly outside the current scope.

## 8. `APIError`

```swift
enum APIError: Error, Sendable {
    case transport(URLError)
    case unacceptableStatus(Int)
    case decoding(DecodingError)
}
```

| Case | Produced by | Message shown |
|---|---|---|
| `.transport` with `.notConnectedToInternet` | `URLSession` | "No internet connection." + Retry ([BR-9](01-Specification.md#4-behaviour-rules)) |
| `.transport`, any other `URLError` | `URLSession` | "Couldn't reach the server." + Retry |
| `.unacceptableStatus` | status validation | "Something went wrong." + Retry |
| `.decoding` | `JSONDecoder` | "Something went wrong." + Retry |

Only the offline case gets bespoke copy, because it is the only one the user can act on.

`CancellationError` is deliberately **not** an `APIError` case.
A cancelled request is not a failure — it is a request the app itself decided to abandon — and it must never reach an error slot.
It propagates as itself and is discarded by the caller ([BR-8](01-Specification.md#4-behaviour-rules)).
Folding cancellation into the error enum is the single most common way to end up flashing an error row during a pull-to-refresh.

`.decoding` carries the underlying `DecodingError` even though the user never sees it: it goes to the log, and a decoding failure in production is the one error here that means *the contract broke*.

## 9. Request pipeline

`APIClient.send` does exactly this, in this order:

1. Build the URL with `URLComponents` — never string concatenation, never interpolation into a path.
2. `try await session.data(for: request)`, wrapping any thrown `URLError` in `.transport`.
3. Cast the response to `HTTPURLResponse`; a non-HTTP response is `.transport` with `.badServerResponse`.
4. Validate the status code against `200..<300`; anything else is `.unacceptableStatus`.
5. `try Task.checkCancellation()` — cheap, and it means a request abandoned during the download never pays for a decode.
6. Decode with a `JSONDecoder`, off the main actor, wrapping any `DecodingError` in `.decoding`.
7. Map DTO to model and return.

Step 5 sits **between** the download and the decode on purpose.
That is the only point in the pipeline where a meaningful amount of work is still ahead and the result may already be unwanted.

The checkpoint is injected as a synchronous closure whose production default is
`Task.checkCancellation()`. This is a coordination input, not a second transport seam:
the deterministic test lets the real stubbed `URLSession` finish, makes the checkpoint
throw `CancellationError`, and uses a response type that records a failure if decoding
is entered. That proves the ordering without relying on scheduler timing.

## 10. What never crosses this boundary

The layer above the service never sees:

- `URLRequest`, `URLResponse`, `HTTPURLResponse`, or raw `Data`;
- a `DecodingError` outside the `.decoding` wrapper;
- a DTO type — they are `private` to the service file wherever the language allows;
- a page *URL* — only a page *number* ([section 3](#3-the-cursor-infonext-becomes-nextpage-int)).

If any of these show up in `CharacterListViewModel`, the boundary has failed and no amount of folder structure will fix it.
