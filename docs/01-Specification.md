# Specification — Pagination & Async Images

## 1. Goal

A learning iOS app with two independent tabs: an endless Character feed and an endless
Episode feed from a public API. Characters additionally support two layouts, status and
name queries, local favorites, and a detail screen.

The learning goals take priority over the product goals. There are three of them, and
everything in this document exists to serve one of them:

1. **Pagination** — two endless feeds with explicit state, correct duplicate-request
   guards, and correct behaviour when replacement requests race in-flight pages.
2. **Asynchronous images without `AsyncImage`** — a shared loader with a bounded memory
   cache, request deduplication, and reference-counted cancellation.
3. **An API layer over `URLSession`** — `async/await`, `URLComponents`, typed errors,
   decoding off the main actor, and cooperative cancellation.

The explicit anti-pattern for this project is reaching for a framework or system
component that hides the mechanism being practised. `AsyncImage` is banned for exactly
this reason ([BR-13](#4-behaviour-rules)), as is any third-party networking or image
library.

## 1.1 Code quality bar — the base requirement

This is the most important requirement in the document, and it is not open to
compromise.

**Code is written at the level of a Senior iOS Engineer working in production on a
large product with a large team.**

Concretely, every decision is judged by three questions:

1. **Will it hold at scale?** Not merely “is it enough for two tabs”, but “is it enough
   for sixty screens, eight features, and fifteen engineers working in parallel”.
2. **Will another engineer understand it without me?** The code and documentation are
   written for a colleague joining a year from now, with no access to the author.
3. **Can it be changed safely?** A changed requirement must not force edits in three
   layers or break behaviour that no test covers.

Practical consequences that apply throughout:

- layers and boundaries are respected literally, even where one use site makes them
  look redundant;
- every architectural fork is decided explicitly and recorded as an ADR;
- public behaviour is pinned by tests before other code relies on it;
- the code contains no `TODO`, `FIXME`, `print`, force unwrap, force try, force cast, or
  commented-out blocks;
- names are part of the documentation;
- any simplification made for speed is recorded as technical debt.

### Scope size ≠ quality level

These axes remain separate:

| Axis | Value in this project |
|---|---|
| **Feature scope** | two tabs, two list endpoints, one Character detail screen, and local layout/favorite preferences; no auth or feed persistence |
| **Engineering quality** | production-grade boundaries, concurrency, accessibility, localisation, tests, and warning policy |

A memory-only image cache instead of a disk cache is a scope decision. An unbounded
memory cache would be a quality reduction and is forbidden by [BR-12](#4-behaviour-rules).
Engineering standards are detailed in
[Architecture, section 8](03-Architecture.md#8-engineering-quality-standards).

## 2. Terminology

One concept has one name in types, folders, files, tests, and UI copy.

| Term | Meaning |
|---|---|
| **Character** | A person-like API resource shown in the Character feed and detail screen. |
| **Episode** | An episode resource shown in the Episode feed. |
| **Character query** | The selected status filter plus the trimmed optional name. Each combination owns its own server-paginated feed. |
| **Feed** | The ordered sequence for one resource and query, delivered page by page. Each tab owns its feed independently. |
| **Page** | One API response of items plus the cursor to the next page. |
| **Cursor** | `nextPage: Int?`; `nil` means that feed has ended. |
| **Trigger** | An eligible row or card appearing near the end of a feed. The configured distance is currently zero, so this means the final item. |
| **Generation** | A counter advanced when an operation supersedes a prior request; stale completions are discarded. |
| **CacheKey** | The normalized form of an image URL, used by both the cache and in-flight table. |
| **In-flight** | Work that started and has not finished. |
| **Observer** | A view currently awaiting one shared image download. The count drives image cancellation. |

Project-owned names do not use `Manager`, `Helper`, `Util`, `Mock`, or `AsyncImage`.
`load` and `fetch` are not used interchangeably for the same operation.

## 3. Screens

### 3.1 Tab root

- Two accessible tabs: Characters and Episodes.
- Each tab has its own retained view model and navigation container.
- Switching tabs preserves loaded pages and in-flight pagination work and never starts a
  duplicate first-page request ([BR-15](#4-behaviour-rules),
  [ADR-31](03-Architecture.md#adr-31--retained-tab-view-models-own-pagination-task-lifetime)).

### 3.2 Character list

- List and adaptive grid layouts selectable from a localized toolbar menu. The grid
  fits as many cards as the available content width allows while respecting a
  minimum readable card width.
- The selected layout is restored across app launches; switching layouts is
  presentation-only. The selected List/Grid mode is persisted; the grid's derived
  column count is recalculated when its available width changes and is not persisted.
- Server-side status filtering: All, Alive, Dead, and Unknown.
- Server-side name search with a two-second debounce. Name and status compose.
- Endless pagination, a next-page loading footer, pull-to-refresh, and manual Retry.
- A filtered first-page `404` is a localized no-results state; other failures use the
  two error slots from [section 5](#5-error-presentation).
- Every item has an accessible local favorite control. Toggling the star never selects
  the item or performs a remote request.
- Selecting the item opens Character detail.

Presentation states are `loadingFirst`, `loaded`, `loadingNext`, `refreshing`,
`failedFirst`, `failedNext`, `noResults`, and `endOfFeed`. Legal transitions are in
[04-Pagination](04-Pagination.md).

### 3.3 Character detail

- Large decorative image, name, species, gender, status, origin, and current location.
- No Character request of its own; the selected `Character` is already available.
- Uses the shared image loader, so the image is normally a memory-cache hit.
- Uses the same local favorite identifiers and toggle action as list and grid.
- Hides the tab bar while pushed and restores it when popped.

### 3.4 Episode list

- A list of episode code, title, and air date.
- Independent endless pagination, pull-to-refresh, loading footer, full-screen first-page
  failure, inline later-page failure, and manual Retry.
- No image, filtering, search, favorite control, or detail navigation in the current
  scope ([BR-18](#4-behaviour-rules)).

## 4. Behaviour rules

Every rule has an identifier cited by code, documentation, and tests. A rule without a
test that fails when the rule is removed does not exist.

| ID | Rule | Where it lives |
|---|---|---|
| **BR-1** | Page size belongs to the API. Neither feature computes a page number, offset, or end-of-feed state from `items.count`. | both list view models |
| **BR-2** | A pagination trigger is accepted only while the feature is idle/loaded and its cursor is non-nil. Failed states do not auto-retry; Retry is a tap, not a scroll or timer. | both list view models |
| **BR-3** | The current trigger is the final item appearing. Characters express that policy as `prefetchDistance = 0`; changing the constant changes the trigger window without changing the view. | both list views and view models |
| **BR-4** | `hasMore` is derived only from `nextPage != nil`. | `Page<T>` and both view models |
| **BR-5** | A first-page failure with no visible feed is full-screen. A later-page or refresh failure is inline and preserves every visible item. | both list view models and views |
| **BR-6** | Retry is manual. An ordinary first/next failure repeats the failed page. A failed Character refresh intentionally continues from its preserved pre-refresh cursor; a failed Episode refresh repeats page 1 because Episodes retains the failed operation kind. | both list view models |
| **BR-7** | Refresh cancels superseded page work, advances the generation, requests page 1, and keeps existing rows visible until success replaces them. It does not clear the image cache. | both list view models |
| **BR-8** | A completion carrying a stale generation is discarded without mutating state. Cancellation is cooperative and is never the sole race guard. | both list view models |
| **BR-9** | Offline is a transport error, not a mode. `URLError.notConnectedToInternet` gets dedicated localized copy in the ordinary error slots. | `APIError` → `ErrorMessageFactory` |
| **BR-10** | Concurrent observers of the same normalized image URL produce one network request. | `ImageLoader` in-flight table |
| **BR-11** | A shared image download is cancelled only when its last observer leaves. | `ImageLoader` reference counting |
| **BR-12** | The memory-only image cache is bounded by both count and decoded-byte cost and is emptied on memory pressure. | `ImageMemoryCache` |
| **BR-13** | `AsyncImage` appears nowhere as a type use in the codebase. | repository policy test |
| **BR-14** | Favorite state is local and persists only Character identifiers. Toggling never performs a remote request or stores a `Character`. | favorite store and Character view model |
| **BR-15** | Tab switching preserves each feature's view model, navigation container, loaded pages, cursor, and in-flight page work. Reappearance never duplicates page 1. | `CompositionRoot`, both list view models |
| **BR-16** | Character layout is List or Grid, restores before first render, and changes presentation only. It does not reload or persist feed/query/navigation state. | layout store and Character presentation |
| **BR-17** | Character status and trimmed name are server query parameters. They compose; status changes reload immediately, typing debounces for two seconds, and stale query results cannot overwrite the current feed. | Character service and view model |
| **BR-18** | Episodes owns an independent list-only paginator. Its current model is identifier, name, episode code, and air date; Episode filtering and detail are not implemented. | Episodes feature |
| **BR-19** | When Grid is selected, fit as many cards as the available content width permits while preserving a minimum readable card width. Derive the column count from current width, do not persist it, and change presentation only. | Character grid presentation |

BR-3 and BR-11 deliberately differ from the historical `docs/spec.md`. The tradeoffs
are recorded in [ADR-06](03-Architecture.md#adr-06--the-trigger-is-the-last-row) and
[ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation).

## 5. Error presentation

There are two recoverable-error slots plus the Character no-results state.

| Situation | Slot | Content |
|---|---|---|
| First page fails and no feed is visible | full-screen | localized message and Retry |
| Later page fails | inline footer | localized message and Retry; loaded pages remain |
| Refresh fails | inline footer | localized message and Retry; prior feed remains |
| Filtered Character page 1 returns `404` | full-screen no-results state | localized guidance to change name or status; no Retry |
| An image fails | image placeholder | broken-image symbol; no alert or retry button |

Alerts are not used for load failures. Presentation copy is selected by
`ErrorMessageFactory`; only the offline transport case gets bespoke wording ([BR-9](#4-behaviour-rules)).

## 6. Explicitly out of scope for the current version

These are feature-scope decisions, not permission to lower the quality of implemented
behaviour:

- **disk image caching** — the bounded cache is memory-only ([BR-12](#4-behaviour-rules));
- **offline feed persistence** — no cached pages, request queue, reachability monitor, or
  offline mode;
- **feed/query/navigation persistence** — only Character layout and favorite identifiers
  survive relaunch; loaded pages, cursors, selected status, search text, failures, and
  navigation do not;
- **unused wire fields** — Character `type`, episode URL array, `url`, and `created`, plus
  Episode character URL array, `url`, and `created`, do not cross into app models;
- **Episode filtering, search, favorites, images, or detail**;
- **a second language**.

Localisation infrastructure is complete despite the last scope cut: every static
displayed and accessibility string is catalog-backed, and adding a language requires
catalog work rather than Swift edits.

## 7. Done criteria

1. Both tabs load page 1 and append cursor-provided pages as the user reaches the end.
2. End-of-feed stops requests and shows no loading footer.
3. First-page and later-page errors render in their specified slots; manual Retry repeats
   the documented operation.
4. Pull-to-refresh preserves visible rows until page 1 replaces them, with stale
   completions discarded.
5. Tab switches preserve independent Character and Episode state without duplicate page
   requests or cross-contamination.
6. Character List/Grid, layout restoration, status filtering, debounced name search,
   no-results presentation, detail navigation, and local favorites behave as specified.
7. Fast scrolling produces neither duplicate page requests nor duplicate image downloads.
8. Every rule BR-1…BR-19 has coverage that fails when the rule is removed.
9. No test touches the live API; unit and UI tests use deterministic seams and fixtures.
10. The project builds in Swift 6 mode with strict concurrency and warnings-as-errors,
    with no app-source or concurrency warning.
11. All unit and UI tests pass on the canonical simulator destination.
12. No explicitly out-of-scope feature has been partially introduced.

All twelve criteria were re-audited against every production and test source file on
2026-08-09. The clean canonical build and all 150 tests passed; the exact verification
record and external Xcode diagnostics are in the
[development-plan completion audit](07-Development-Plan.md#final-completion-audit--2026-08-09).
