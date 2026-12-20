# Testing strategy

Swift Testing for unit tests, XCTest for UI tests ([ADR-11](03-Architecture.md#adr-11--swift-testing-for-unit-tests-xctest-for-ui)).

## 1. The pyramid

| Level | Covers | Count | Speed |
|---|---|---|---|
| Pure functions | `CacheKey` normalisation, cursor parsing, `Status` decoding, cache cost | most | microseconds, synchronous |
| Decoding | DTO → model against a captured fixture | many | microseconds |
| API layer | `APIClient` against a stubbed `URLProtocol` | moderate | milliseconds |
| View model | page sequencing, refresh races, error states | moderate | milliseconds, async |
| `ImageLoader` | dedup, reference counting, cancellation | moderate | milliseconds, async |
| UI | focused offline integration and presentation scenarios | twelve | seconds |

The bottom two rows carry the project.
Everything interesting here is a concurrency property, and concurrency properties are not something a UI test can pin down.

## 2. The two seams

There are exactly two places where external data sources are replaced, and choosing them well is most of what makes these tests deterministic.

**Above the network: a fake `CharacterService`.**
Everything in `CharacterListViewModel` is tested against a fake conforming to [the one-method protocol](02-API-Contract.md#7-the-service-protocols).
The fake is programmable per page — a result, an error, or a suspension the test releases by hand — which is what makes the [race table](#4-pagination-test-cases) testable at all.

```swift
actor FakeCharacterService: CharacterService {
    enum Response { case page(Page<Character>), failure(APIError), suspend }
    func stub(page: Int, with response: Response)
    func release(page: Int)          // resumes a suspended request
    var requestedPages: [Int] { get } // the spy half: order and count both matter
}
```

`requestedPages` is why this is a `Spy` as well as a `Stub`: half the pagination rules are about a request *not* being made, and "no request happened" is only assertable against a recorded list.

**At the network: a stubbed `URLProtocol`.**
`APIClient` and `ImageLoader` are tested against a custom `URLProtocol` registered on an ephemeral `URLSessionConfiguration` ([ADR-12](03-Architecture.md#adr-12--urlprotocol-stub-not-a-mocked-urlsession)).
Real `URLSession`, real status-code handling, real `URLError` production; only the transport underneath is canned.

The stub needs three capabilities beyond returning bytes, and each maps to a specific test:

| Capability | Needed for |
|---|---|
| Count requests per URL | [BR-10](01-Specification.md#4-behaviour-rules) — N observers, one download |
| Hold a response until released | racing two observers deterministically, with no `Task.sleep` |
| Record that `stopLoading()` was called | [BR-11](01-Specification.md#4-behaviour-rules) — proving a download was actually cancelled |

That third one is the trick that makes reference counting testable.
`URLProtocol.stopLoading()` is what `URLSession` calls when a request is cancelled, so it is a direct, non-inferential observation of the thing under test.

**Naming.** `Stub` returns a configured value, `Spy` records calls, `Fake` is a working simplification.
`Mock` is not used — in the Swift community it has come to mean all three and therefore means nothing.

All of it lives in `PaginationAndAsyncImagesTests/TestSupport/`, which belongs to the test target only and never ships in the bundle.

**For name-search timing: an injected sleeper.** This is a coordination input rather
than a third data-source seam. `CharacterListViewModel` defaults to a two-second
`Task.sleep` in production. Search tests inject `TestSearchDebounceSleeper`, wait until
each suspension is registered, and release the chosen attempt explicitly. This proves
the exact duration and cancellation ordering without waiting on wall time or adding
`Task.sleep` to a test.

**For the API decode boundary: an injected cancellation checkpoint.** This is another
coordination input, not a data-source seam. `APIClient` defaults it to
`Task.checkCancellation()`. The focused test replaces it with a closure that throws
`CancellationError` after the stub has returned bytes and before `JSONDecoder` runs;
a payload whose decoder records a failure proves decoding was never entered.

## 3. The network policy

**No test touches the real API.** This is a rule, not a preference.

It applies to unit tests, to UI tests, and to anything run in CI.
The UI test gets a fake service injected through a launch argument, so the app under test runs its real views and its real view model against canned data.
The shared scheme also supplies that launch argument to the hosted unit-test action,
so constructing the app during any test cannot silently select the live services.

The reasons are ordinary and worth stating anyway: a test that needs the internet fails on a plane, fails when the API is down, and cannot exercise a single one of the interesting cases — a page that fails, a response that arrives after a refresh, a download cancelled mid-flight.
The cases this project exists to test are precisely the ones the real network will not produce on demand.

GitHub Actions runs the offline policy tests and verification script on every push to `main` and every pull request, and on manual dispatch. The Codex-dependent `ProjectRuleTests` skip when the CLI is unavailable, because CI does not install an AI coding tool. GitHub Actions does not configure API access or make any live request. `macos-latest` uses the default `iPhone Air` simulator, while `macos-15` sets `VERIFY_DEVICE=iPhone 16` because the default Xcode 16.4 image on that runner has no iPhone Air simulator.

Captured fixtures are the suite's points of contact with reality. They are checked in
and updated deliberately; deliberately malformed and server-failure fixtures are small,
local variants used only to exercise error paths that the live API cannot reliably
produce on demand.

**No `Task.sleep` in any test.** Timing-based synchronisation is how a suite becomes flaky on a loaded CI machine. Every ordering requirement is expressed by releasing a suspended stub, which is exact.

## 4. Pagination test cases

Against `FakeCharacterService`. Each row of the [race table](04-Pagination.md#8-race-scenarios) appears here.

### Sequencing

| Test | Expectation |
|---|---|
| First load requests page 1 | `requestedPages == [1]` |
| SwiftUI start signal repeats while page 1 is suspended | still one page-1 request; retained tab work continues |
| Successful page 1 with cursor 2 | `state == .loaded`, 20 items |
| Trigger after page 1 | `requestedPages == [1, 2]`, items appended not replaced |
| Non-zero prefetch distance | the row before the configured window does nothing; the first eligible row requests page 2 |
| Trigger fires three times before the response | `requestedPages == [1, 2]` — **not** `[1, 2, 2, 2]` |
| Page arrives with `nextPage == nil` | `state == .endOfFeed` |
| Trigger while `.endOfFeed` | no new request |
| Feed is exactly one page | `.loadingFirst` → `.endOfFeed`, never `.loaded` |
| Page size differs from 20 | everything still works — [BR-1](01-Specification.md#4-behaviour-rules) |

### Failure and retry

| Test | Expectation |
|---|---|
| Page 1 fails | `.failedFirst`, `items` empty |
| Page 4 fails | `.failedNext`, the previous 60 items still present |
| Trigger while `.failedNext` | no request — [BR-2](01-Specification.md#4-behaviour-rules) |
| Retry after page 4 fails | requests **4**, not 5 |
| Retry succeeds | `.loaded`, items appended |
| Offline error | `.transport(.notConnectedToInternet)` reaches the state unchanged |

"Retry requests 4, not 5" is the test that pins the cursor-advances-only-on-success decision.
It fails the moment someone moves `nextPage = page.nextPage` out of the success path.

### Refresh races

Each of these suspends the fake, acts, then releases in a chosen order.

| Test | Expectation |
|---|---|
| Refresh while page 3 in flight; page 3 released after | page 3's result discarded; items are the new page 1 only |
| Refresh while page 3 in flight; page 3 released **before** page 1 | still discarded |
| Refresh starts | state is `.refreshing`; existing items remain visible |
| Refresh replaces rather than appends | item count equals one page, not two |
| Refresh fails | `.failedNext`; `items` and cursor both unchanged |
| Two refreshes in a row | the first is discarded; only the second's items are applied |
| `refresh()` does not return before its load finishes | the `.refreshable` spinner behaves |

Row two is the reason the generation counter exists ([ADR-08](03-Architecture.md#adr-08--generation-counter-not-cancellation-alone)).
Delete the generation comparison and it is the only test that goes red — which is exactly what a good test for a subtle rule looks like.

### Status filtering

| Test | Expectation |
|---|---|
| All filter | The request omits `status` entirely |
| Alive, Dead, Unknown filters | Each request sends the matching lowercase `status` query parameter |
| Filter change | Cancels the active request, advances the generation, clears paging, and requests page 1 for the new filter |
| Stale response | A response for the prior filter cannot overwrite the new result set |
| Filtered first-page 404 | Becomes the intentional no-results state ([ADR-23](03-Architecture.md#adr-23--a-filtered-first-page-404-means-no-results)) |
| Later-page 404 | Remains an inline recoverable failure |
| Retry | Reuses the selected filter and the failed page |
| Offline UI | Selecting a filter reloads status-specific fixture rows without network access |

### Character layout preference

| Test | Expectation |
|---|---|
| First launch | An empty isolated `UserDefaults` suite makes a new view model use List |
| Restoration | A new store and view model restore a saved Grid value from the same isolated suite |
| Replacement | Saving List after Grid replaces the prior value rather than accumulating state |
| Invalid value | An unrecognized stored raw value falls back to List |
| Suite isolation | Saving Grid in one isolated suite cannot change a view model backed by another suite |
| Presentation-only boundary | Persisting layout does not request data or mutate items, cursor, filter, search text, favorites, failure state, or an active refresh |

### Adaptive Character grid

| Test | Expectation |
|---|---|
| Column policy | The grid fits the maximum number of cards allowed by the available content width and the named minimum readable card width |
| Width boundary | Widths immediately below and at each column-count boundary produce the expected count without a card narrower than the minimum |
| Mode persistence | Only List/Grid is persisted; changing the available width changes the derived column count without changing the saved mode |
| Presentation-only boundary | A width change does not request data or mutate items, cursor, filter, search text, favorites, failure state, refresh, or navigation |
| Offline UI | In Grid mode, compact and wide layouts show the expected number of columns; resizing or rotating preserves visible characters and feature state |

### Character name search

| Test | Expectation |
|---|---|
| Name query | A non-empty query adds `name`; blank and whitespace-only input omit it |
| Debounce | Only the final edit after the injected two-second suspension resets paging and requests page 1 |
| Query and status | The request includes both current parameters |
| Reset and replacement | A query clears the old paging cursor, requests page 1, and replaces rather than appends the prior feed |
| Stale response | The prior query is cancelled and its eventual response cannot overwrite the new result set |
| No match | A first-page 404 for a name query becomes the intentional no-results state |
| Later-page 404 | A later search page remains an inline recoverable failure |
| Clear query | The current status-filtered feed reloads without `name` |
| Status change | Cancels the pending debounce and immediately requests page 1 with the current text and selected status |
| Refresh | Cancels the pending debounce and immediately refreshes page 1 with the current text and status |
| Retry | Reuses the active name, status, and failed page |
| Offline UI | Name search composes with status, clears back to the status feed, and presents useful no-results copy without network access |

These cases use the fake service, the controllable sleeper, and the launch-argument
fixture service; none waits on the real API or uses `Task.sleep` in test code.

### Character favorites

| Test | Expectation |
|---|---|
| Store round trip | Saving favorite identifiers in an isolated `UserDefaults` suite restores exactly those identifiers through a new store instance |
| Toggle persistence | Adding and removing identifiers saves every intermediate result |
| Invalid persisted data | Invalid containers resolve to an empty set and invalid array members are ignored safely |
| Pre-load restoration | A view model reports the saved identifier as favorite before its suspended first page completes |
| Shared presentation state | List, grid, and detail derive favorite state from the same view-model identifier set |
| Immediate presentation updates | Each visible control changes label, symbol value, and selected state immediately; switching presentation reflects the same state |
| Local-only boundary | A favorite toggle makes no `CharacterService` request |
| Identifier-only boundary | The isolated persistent domain contains one sorted `[Int]`; no `Character`, page, cursor, filter, query, failure, or navigation value is stored |
| Character-state preservation | Toggling preserves items, next-page retry, selected layout, status filter, search text, failure state, and navigation |
| Control boundary | Activating list or grid favorite controls does not navigate; activating the detail control does not pop detail |
| Offline UI | List, grid, detail, and full relaunch expose stable identifiers, localized labels, `star`/`star.fill` state, and the accessible selected trait without network access |
| Suite isolation | Unique suites are cleared after each unit test, separate suites cannot observe one another, and ordinary UI launches override prior favorite persistence |

`UserDefaultsCharacterFavoriteStoreTests`, `CharacterListViewModelFavoriteTests`,
`FavoriteButtonTests`, and the two favorite UI scenarios implement this table. The
complete unit and offline UI suite is required before Step 23 can remain checked.

### Episode list state-machine comparison

The Episode list repeats the pagination tests through its independent `LoadKind` and
`Phase` implementation rather than reusing Character test helpers.

| Test | Expectation |
|---|---|
| First load called twice while suspended | page 1 is requested once and its result still reaches `.loaded` |
| Successful first page | display-ready episode states are exposed and state becomes `.loaded` |
| Last item appears | the cursor page is requested and appended |
| Last item appears repeatedly while loading | one next-page request |
| Cursor is `nil` | `.endOfFeed`; later appearances make no request |
| First page fails, then Retry | `.failedFirst`; Retry repeats `.first` |
| Next page fails, then Retry | existing rows survive; Retry repeats `.next` |
| Refresh starts and succeeds | `.refreshing` retains rows, then page 1 replaces them |
| Superseded next page completes | generation mismatch discards it without leaving `.refreshing` |
| Refresh fails, then Retry | `.failedNext`; Retry repeats `.refresh` and requests page 1 |

The final row deliberately differs from Characters and pins the operation-oriented
retry semantics selected in [ADR-26](03-Architecture.md#adr-26--episodes-separates-load-intent-from-presentation-state).

## 5. API layer test cases

Against the `URLProtocol` stub and the captured fixture.

| Area | Test | Expectation |
|---|---|---|
| URL building | `page: 3` | path `/character`, query `page=3`, built via `URLComponents` |
| Status | `200` | decodes |
| Status | `404` | `.unacceptableStatus(404)` — **not** end of feed ([02-API-Contract §2](02-API-Contract.md#requesting-a-page-beyond-the-end)) |
| Status | `500` | `.unacceptableStatus(500)` |
| Transport | stub throws `URLError(.notConnectedToInternet)` | `.transport`, code preserved |
| Decoding | truncated JSON | `.decoding` |
| Cancellation | injected checkpoint throws after download and status validation | `CancellationError`, **not** an `APIError` case, and decoding is never entered |
| Cursor | `info.next` is a page-2 URL | `nextPage == 2` |
| Cursor | `info.next` is `null` | `nextPage == nil` |
| Cursor | `info.next` has no `page` query item | `.decoding` — **not** `nil` ([02-API-Contract §3](02-API-Contract.md#3-the-cursor-infonext-becomes-nextpage-int)) |
| Mapping | fixture record | `imageURL` is a `URL`; `type`/`episode`/`url`/`created` absent from the model |
| `Status` | `"Alive"`, `"alive"`, `"ALIVE"` | `.alive` |
| `Status` | `"Dead"`, `"unknown"` | `.dead`, `.unknown` |
| `Status` | `"Schrödinger"` | `.unknown`, does not throw — [02-API-Contract §5](02-API-Contract.md#5-status-decoding) |
| `Place` | `url` is `""` | decodes fine |

### Episodes

| Area | Test | Expectation |
|---|---|---|
| URL building | `page: 3` | path `/episode`, query `page=3`, built via `URLComponents` |
| Mapping | captured `Pilot` record | `id`, `name`, `episodeCode`, and `airDate` map correctly; `characters` is absent from `Episode` |
| Cursor | captured `info.next` | `nextPage == 2` |
| Cursor | `info.next` is `null` | `nextPage == nil` |
| Status | captured no-match `404` and synthetic `500` | `.unacceptableStatus(404)` and `.unacceptableStatus(500)` |
| Transport | stub throws `URLError(.notConnectedToInternet)` | `.transport`, code preserved |
| Decoding | deliberately malformed fixture | `.decoding` |
| Cancellation | cancel a gated request | `CancellationError`, not `APIError` |

`episode-page-1.json` and `episode-no-match-404.json` are reduced deterministic fixtures
from live captures. `episode-malformed.json` and `episode-server-error-500.json` are
authored local error fixtures; no unit test depends on live API availability.

The last cursor row and the `"Schrödinger"` row are the two that look pedantic and are not.
One turns a silent truncated feed into a visible error; the other stops one unrecognised value from destroying a whole page.

## 6. Image loading test cases

### `CacheKey` — parameterised

| Input pair | Same key? |
|---|---|
| `https://x.com/a.jpg` and `HTTPS://X.COM/a.jpg` | yes |
| `https://x.com/a.jpg` and `https://x.com/A.jpg` | **no** — paths are case-sensitive |
| `https://x.com/a.jpg` and `https://x.com:443/a.jpg` | yes |
| `https://x.com/a.jpg#top` and `https://x.com/a.jpg` | yes |
| `https://x.com/a?b=1&c=2` and `https://x.com/a?c=2&b=1` | yes |
| `https://x.com/a/` and `https://x.com/a` | **no** |

### `ImageMemoryCache`

| Test | Expectation |
|---|---|
| Store then read | returns the same image |
| Cost is the decoded size | `bytesPerRow * height`, not `data.count` |
| Memory-warning notification | cache is empty afterwards |
| Limits are set | `countLimit == 100`, `totalCostLimit == 100 MB` |

The last one reads like testing a constant, and it is — but the constant *is* the decision ([ADR-09](03-Architecture.md#adr-09--memory-only-image-cache-with-explicit-bounds)), and nothing else would notice it being deleted.

### `ImageLoader` — the important ones

| Test | Setup | Expectation |
|---|---|---|
| Deduplication | 10 concurrent `image(for:)` on one URL, response gated | stub counts **1** request; all 10 receive the image |
| Cache hit skips the network | load, await, load again | still 1 request |
| Different URLs | 2 concurrent, different URLs | 2 requests |
| Last observer cancels | 1 observer, cancel it | stub records `stopLoading()`; nothing written to the cache |
| One of two cancels | 2 observers, cancel one | **no** `stopLoading()`; the survivor receives the image |
| Both cancel | 2 observers, cancel both | `stopLoading()` recorded once |
| Entry is removed on completion | complete a load | the in-flight table is empty |
| Entry is removed on cancellation | cancel the last observer | the in-flight table is empty |
| New observer after teardown | cancel the last observer, then request the same URL | a **second** request starts; it completes normally |
| Identity guard | as above, then release the first download's task | the second entry survives — [05-Image-Loading §4](05-Image-Loading.md#4-reference-counted-cancellation) |
| Cancelled caller throws | cancel one of two observers | that caller gets `CancellationError`, not an image |
| Failure is not cached | stub returns 500 | nothing in the cache; a retry issues a new request |

The last two rows of the identity group are the ones worth writing first.
"New observer after teardown" and "identity guard" together cover the race that the `UUID` on `Entry` exists for, and neither is reachable by scrolling around in the simulator hoping to see it.

## 7. UI tests

XCTest scenarios use Character and Episode fixture services injected by one shared
launch argument:

1. Paginate the Character list and locate activatable rows by stable identifier.
2. Switch to the adaptive grid after loading a second page; verify the loaded
   character and its combined accessibility label remain present.
3. Select a status filter and verify the status-specific fixture feed replaces the
   prior Character result set.
4. Paginate both resources, switch tabs, and verify each tab retains only its own
   loaded pages.
5. Paginate Episodes and verify each row exposes a stable identifier plus one localized
   accessibility label combining episode code, title, and air date.
6. Push a character detail screen, verify the tab bar is hidden, then pop and verify
   the identified runtime tab button returns.
7. At the largest accessibility Dynamic Type category, verify both Character layouts,
   both identified tab buttons, and the Episode list remain accessible and usable.
8. Repeat both tabs and both Character layouts in dark mode.
9. Select Grid after loading a second Character page, push detail, terminate, and
   relaunch; verify Grid is restored while the loaded page and navigation path are not.
10. Select a status, search by name, clear back to that status feed, and verify an
    unmatched search shows localized no-results guidance that applies to either input.
11. Toggle one character through list, grid, and detail; verify immediate shared star,
    label, selected-state, and navigation behavior through stable runtime identifiers.
12. Terminate and relaunch after favoriting a character; verify the identifier is
    restored while loaded pages and navigation are not.
13. In Grid mode, exercise compact and wide content widths, including a supported
    rotation or iPad layout; verify the column count adapts while loaded characters,
    pagination, queries, favorites, and navigation remain intact.

No network, no timing assertions, no screenshot comparison.
A UI test here proves the wiring is connected; every behavioural claim is made one level down where it can be made precisely.

The layout-store tests use a unique `UserDefaults` suite per case and remove its
persistent domain after the assertion. The view-model layout tests prove persistence
changes presentation only across loaded, next-page, failed, and refreshing states.
Every ordinary UI scenario explicitly supplies List through the argument domain; only
the relaunch scenario removes that override so it can observe the saved Grid value.
Favorite-store tests use the same unique-suite discipline. Ordinary UI scenarios also
override favorite persistence with invalid empty input; only the favorite relaunch
scenario removes that override after first writing its own deterministic identifier set.

## 8. Not tested

- Pixel-level SwiftUI rendering. The adaptive column policy and its visible behavior
  across supported content widths are covered by focused and offline UI tests.
- `NSCache`'s internal eviction algorithm — only that the limits are set and that a memory warning empties it.
- `URLSession`'s HTTP implementation — the stub sits below it deliberately, so everything above stays real.
- The real API's availability. That is what the checked-in fixture is for.

## 9. Behaviour-rule coverage

Every rule in [01-Specification](01-Specification.md#4-behaviour-rules) maps to at least one test that fails when the rule is removed.

| Rule | Test |
|---|---|
| BR-1 | "page size differs from 20" ([§4](#4-pagination-test-cases)) |
| BR-2 | "trigger fires three times", "trigger while `.failedNext`" |
| BR-3 | default last-row trigger plus the injected non-zero prefetch-window boundary test |
| BR-4 | "page arrives with `nextPage == nil`", "trigger while `.endOfFeed`" |
| BR-5 | "page 4 fails: previous 60 items still present" |
| BR-6 | "retry requests 4, not 5" |
| BR-7 | "refresh replaces rather than appends", "refresh fails: items unchanged" |
| BR-8 | "page 3 released before page 1" ([§4](#4-pagination-test-cases)) |
| BR-9 | "offline error reaches the state unchanged" ([§4](#4-pagination-test-cases)) |
| BR-10 | "10 concurrent requests → 1 request" ([§6](#6-image-loading-test-cases)) |
| BR-11 | "one of two cancels", "last observer cancels" |
| BR-12 | "limits are set", "memory-warning notification", "cost is the decoded size" |
| BR-13 | source scan for `AsyncImage` ([ADR-03](03-Architecture.md#adr-03--no-asyncimage-no-third-party-libraries)) |
| BR-14 | "the store persists only one sorted identifier array", "toggling identifiers adds and removes them and persists every result", "favorite toggles preserve paging layout query failure and retry state", and the two offline favorite UI scenarios ([§4](#character-favorites)) |
| BR-15 | duplicate first-load guards plus the offline two-tab retention scenario |
| BR-16 | isolated layout-store restoration/replacement tests and the relaunch UI scenario |
| BR-17 | debounce, query composition, reset, stale-response, retry, no-results, and offline UI search tests ([§4](#character-name-search)) |
| BR-18 | independent Episode state-machine/service tests and Episode offline UI scenarios |
| BR-19 | adaptive column-policy tests and offline compact/wide UI scenarios ([§4](#adaptive-character-grid)) |

If a rule is added to the specification, a row is added here in the same commit.
A rule with no row is a rule that will be broken without anyone noticing.

## 10. Repository policy tests

`RepositoryPolicyTests` makes the project-wide Definition of Done executable where the
compiler cannot express it. It proves that every String Catalog key is used, direct
static SwiftUI text values are catalog keys, banned source constructs are absent,
folder dependency and DTO boundaries hold, logger categories are exact, compiler
warnings are errors in both configurations, and the shared test action always selects
fixture services. These checks complement type-level and behaviour tests; they do not
pretend that folders provide compiler module isolation ([ADR-32](03-Architecture.md#adr-32--one-target-is-retained-with-executable-boundary-guards)).
