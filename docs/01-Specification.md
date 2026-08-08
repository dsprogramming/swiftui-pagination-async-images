# Specification — Pagination & Async Images

## 1. Goal

A learning iOS app that shows an endless list of characters from a public API.

The learning goals take priority over the product goals.
There are three of them, and everything in this document exists to serve one of them:

1. **Pagination** — an endless feed with a single source of truth, correct guards against duplicate requests, and correct behaviour when a refresh races an in-flight page.
2. **Asynchronous images without `AsyncImage`** — a shared loader with a memory cache, request deduplication, and reference-counted cancellation.
3. **An API layer over `URLSession`** — `async/await`, `URLComponents`, typed errors, decoding off the main actor, cooperative cancellation.

The explicit anti-pattern for this project: reaching for a framework or a system component that hides the mechanism being practised.
`AsyncImage` is banned for exactly this reason ([BR-13](#4-behaviour-rules)), and so is any third-party networking or image library.

## 1.1 Code quality bar — the base requirement

This is the most important requirement in the document, and it is not open to compromise.

**Code is written at the level of a Senior iOS Engineer working in production on a large product with a large team.**

Concretely, every decision is judged not by "does it work" but by three other questions:

1. **Will it hold at scale?** Not "is it enough for two screens", but "is it enough for sixty screens, eight features and fifteen engineers working in parallel".
2. **Will another engineer understand it without me?** The code and the documentation are written for a colleague joining a year from now, with no access to the author.
3. **Can it be changed safely?** A changed requirement must not force edits in three layers, and must not break something no test covers.

Practical consequences that apply at every step:

- layers and boundaries are respected literally, even where it looks redundant in that one spot;
- every architectural fork is decided explicitly and recorded as an ADR, rather than left as an implicit choice in the code;
- the public behaviour of a type is pinned by a test before other code starts relying on it;
- the code contains no `TODO`, no commented-out blocks, no `print`, no force unwrap and no force try;
- the name of a type or a method is part of the documentation: if a comment is needed to explain the name, the name is wrong;
- any simplification made for speed counts as technical debt and is written down, not "remembered".

### Scope size ≠ quality level

These are different axes and they are easy to confuse.

| Axis | Value in this project |
|---|---|
| **Feature scope** | deliberately small: two screens, one endpoint, no auth, no persistence |
| **Engineering quality** | maximal: as in production of a large product |

Everything listed in [section 6](#6-out-of-scope-for-v1) as out of scope is a decision about **feature scope**.
None of it is licence to lower the quality of what is inside the scope.

The difference, in this project's own terms: a memory-only image cache instead of a disk cache is a scope decision, and it is acceptable.
A memory cache with no explicit bound, "because it's only a demo", is a quality reduction, and it is not — see [BR-12](#4-behaviour-rules).

Engineering standards that follow from this requirement — style, warnings, logging, localisation, accessibility — are in [Architecture, section 8](03-Architecture.md#8-engineering-quality-standards).

## 2. Terminology

One concept, one word, in type names, folders, files, tests and UI copy.

| Term | Meaning |
|---|---|
| **Character** | One entry in the feed. The app's only model entity. |
| **Feed** | The full sequence of characters, delivered page by page. |
| **Page** | One API response worth of characters, plus the cursor to the next one. |
| **Cursor** | `nextPage: Int?`. `nil` means the feed has ended. |
| **Trigger** | The event that asks for the next page: the last row appearing. |
| **Generation** | A counter incremented by refresh, used to discard responses belonging to a superseded load. |
| **CacheKey** | The normalised form of an image URL, used for both the cache and the in-flight table. |
| **In-flight** | An image download that has started and not yet finished. |
| **Observer** | A view currently awaiting a given in-flight download. The count of these drives cancellation. |

Words that must **not** appear in the code: `Manager`, `Helper`, `Util`, `Mock`, `AsyncImage`, and `load`/`fetch` used interchangeably for the same operation.

## 3. Screens

### 3.1 Character list

- A `List` of rows: avatar, name, species, status.
- Endless scrolling: the next page is requested when the last row appears ([BR-3](#4-behaviour-rules)).
- A loading indicator at the bottom while the next page is in flight.
- An inline error row with a Retry button when a page beyond the first fails.
- A full-screen error state with Retry when the *first* page fails.
- Pull-to-refresh.
- Tapping a row opens the detail screen.
- An accessible favorite button is available in both list layouts. It switches between
  `star` and `star.fill` without navigating to the detail screen.

Screen states: `loadingFirst`, `loaded`, `loadingNext`, `refreshing`, `failedFirst`,
`failedNext`, `noResults`, `endOfFeed`.
The full state table and the legal transitions are in [04-Pagination, section 2](04-Pagination.md#2-state-and-transitions).

### 3.2 Character detail

- A large image, name, species, gender, status, origin and current location.
- No network request of its own: the character is already in hand from the list.
  The image comes from the shared loader, so it is normally a cache hit and appears instantly.
- An accessible favorite button toggles the same local favorite state as the list.

## 4. Behaviour rules

Every rule has an identifier that the code and the tests cite by number.
A rule with no test that fails when the rule is removed does not exist.

| ID | Rule | Where it lives |
|---|---|---|
| **BR-1** | Page size is the API's, not the app's. Nothing in the app computes a page number, an offset, or "is there more" from `items.count`. | `CharacterListViewModel` |
| **BR-2** | The trigger requests a page only from the `loaded` state and only with a non-nil cursor. No timer, no debounce. In particular a failed state does **not** auto-retry when the trigger fires again — retry is a tap, not a scroll. | `CharacterListViewModel.loadNextPageIfNeeded()` |
| **BR-3** | The trigger is the **last** row appearing. | `CharacterListView` |
| **BR-4** | `hasMore` is derived from the cursor: `nextPage != nil`. | `Page<T>` → view model |
| **BR-5** | A first-page failure shows a full-screen error state. A failure on any later page shows an inline error row and **keeps every page already loaded** on screen. | `CharacterListViewModel` |
| **BR-6** | Retry is manual only, and re-requests the **same** page number that failed. There is no automatic retry and no backoff. | `CharacterListViewModel.retry()` |
| **BR-7** | Pull-to-refresh cancels the in-flight request, increments the generation, and re-requests page 1. Existing rows stay on screen until the new page 1 arrives, then the whole list is replaced. | `CharacterListViewModel.refresh()` |
| **BR-8** | A response carrying a stale generation is discarded without touching any state. Cancellation is cooperative, so a cancelled request can still return data. | `CharacterListViewModel` |
| **BR-9** | Being offline is a transport error, not a separate mode. `URLError.notConnectedToInternet` produces its own user-facing message, rendered in the same error slots as any other failure. | `APIError` → error copy |
| **BR-10** | Two rows showing the same image URL produce exactly **one** network request. | `ImageLoader` in-flight table |
| **BR-11** | A shared download is cancelled only when its **last** observer goes away. One of two observers disappearing does not stop the download. | `ImageLoader` reference counting |
| **BR-12** | The image cache is memory-only and bounded by **both** a count limit and a cost limit, and is emptied on memory pressure. | `ImageMemoryCache` |
| **BR-13** | `AsyncImage` appears nowhere in the codebase. | enforced by review and by a source-scanning test |
| **BR-14** | Favorite state is local and persists only character identifiers across app launches. Toggling it never creates a remote request or stores a `Character` value. | `CharacterFavoriteStore`, `CharacterListViewModel` |

Two of these rules deliberately contradict `docs/spec.md`: BR-3 and BR-11.
Both changes are recorded in the [changes table](README.md#changes-vs-specmd) and justified in [ADR-06](03-Architecture.md#adr-06--the-trigger-is-the-last-row) and [ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation).

## 5. Error presentation

There are exactly two error slots, and every failure lands in one of them.

| Situation | Slot | Content |
|---|---|---|
| Page 1 fails, list is empty | full-screen state | icon, message, Retry button |
| Page *n* > 1 fails | inline row at the bottom of the list | message, Retry button; all loaded rows stay |
| Refresh fails | inline row at the bottom | message, Retry button; the previous list stays intact ([BR-7](#4-behaviour-rules)) |
| An image fails | the row's placeholder | a broken-image symbol; never an alert, never a retry button |

Alerts are not used for load failures.
An alert interrupts, and a failed page is not an interruption — it is a state of the screen.

Message copy is chosen in the presentation layer by the `APIError` case, and only the
offline case gets bespoke wording ([BR-9](#4-behaviour-rules)).

## 6. Out of scope for v1

These are decisions about **feature scope**, not about quality — see [section 1.1](#11-code-quality-bar--the-base-requirement).
Recorded explicitly so that "why isn't this here" never has to be asked:

- **disk cache for images** — v1 is memory only ([BR-12](#4-behaviour-rules));
- **offline mode** — no cached feed, no request queue, no reachability monitoring ([BR-9](#4-behaviour-rules) covers the only offline behaviour there is);
- **feed persistence** — only the character layout preference and favorite identifiers
  survive a relaunch; loaded pages, queries, failures, and navigation live only as long
  as the process;
- **the `episode` array and the `url`/`created` fields** — decoded away, not modelled;
- **translation into a second language.**

The last item concerns the translation only.
The localisation infrastructure is built to the production standard from the start: every user-facing string lives in a String Catalog, no displayed literal appears in code, and adding a second language must come down to filling in the catalogue without touching a single `.swift` file.

## 7. Done criteria

1. The list loads page 1 on appear and keeps appending pages as the user scrolls to the bottom.
2. Reaching the end of the feed stops the requests and shows no spinner.
3. Killing the network mid-feed produces an inline error row; restoring it and tapping Retry continues the feed from the page that failed.
4. Pull-to-refresh returns the list to page 1 without a visible flash of an empty list.
5. Scrolling fast through the list issues no duplicate requests for the same page and no duplicate downloads for the same image.
6. Every rule BR-1…BR-14 is covered by a test that fails when the rule is removed.
7. The project builds in Swift 6 language mode with zero concurrency warnings.
8. No test touches the real API ([06-Testing, section 3](06-Testing.md#3-the-network-policy)).
