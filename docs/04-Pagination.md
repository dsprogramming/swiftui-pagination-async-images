# Pagination

The endless feed, its single source of truth, and everything that can race with it.

## 1. The state

```swift
@MainActor @Observable
final class CharacterListViewModel {
    private var items: [Character] = []
    private(set) var state: CharacterListState = .loadingFirst
    private(set) var layout: CharacterListLayout
    private(set) var filter: CharacterStatusFilter = .all
    private(set) var searchText = ""

    var itemViewStates: [CharacterListItemViewState] {
        viewStateFactory.makeItemViewStates(
            from: items,
            favoriteCharacterIDs: favoriteCharacterIDs
        )
    }

    private var nextPage: Int? = 1
    private var generation = 0
    private var loadTask: Task<Void, Never>?
    private var searchDebounceTask: Task<Void, Never>?

    private let service: CharacterService
}
```

The pagination core remains five pieces of state. Query, presentation-preference, and
favorite state are adjacent because they reset or render that feed, but none replaces a
pagination answer.

| Property | Question it answers | Note |
|---|---|---|
| `items` | what rows exist | survives every transition except a successful refresh ([BR-5](01-Specification.md#4-behaviour-rules)) |
| `state` | what the screen is doing | one enum, not four booleans — see [03-Architecture, section 6](03-Architecture.md#6-presentation) |
| `nextPage` | which page to request next | `nil` means end of feed ([BR-4](01-Specification.md#4-behaviour-rules)); advanced **only on success**, which is what makes retry trivial |
| `generation` | which load is current | incremented by refresh and query replacement ([BR-8](01-Specification.md#4-behaviour-rules)) |
| `loadTask` | what to cancel | one in-flight load at a time; retained-tab lifetime is [ADR-31](03-Architecture.md#adr-31--retained-tab-view-models-own-pagination-task-lifetime) |

There is deliberately **no** `hasMore` boolean and **no** `currentPage` counter.
Both would be derivable from `nextPage`, and a derivable stored property is a second source of truth that eventually disagrees with the first.

`nextPage` advancing only on success is the design decision that carries the most weight downstream.
It means the page that failed is still the page the cursor points at, so [BR-6](01-Specification.md#4-behaviour-rules) — "retry re-requests the same page" — needs no extra state to remember which page that was.

## 2. State and transitions

```swift
enum CharacterListState {
    case loadingFirst
    case loaded
    case loadingNext
    case refreshing
    case failedFirst(APIError)
    case failedNext(APIError)
    case noResults
    case endOfFeed
}
```

| From | Event | To | `items` |
|---|---|---|---|
| `loadingFirst` | page 1 succeeds, cursor non-nil | `loaded` | replaced |
| `loadingFirst` | page 1 succeeds, cursor `nil` | `endOfFeed` | replaced |
| `loadingFirst` | page 1 fails | `failedFirst` | unchanged (empty) |
| `loaded` | trigger, cursor non-nil | `loadingNext` | unchanged |
| `loadingNext` | page succeeds, cursor non-nil | `loaded` | **appended** |
| `loadingNext` | page succeeds, cursor `nil` | `endOfFeed` | **appended** |
| `loadingNext` | page fails | `failedNext` | unchanged |
| `failedFirst` | Retry | `loadingFirst` | unchanged (empty) |
| `failedNext` | Retry | `loadingNext` | unchanged |
| any | refresh starts | `refreshing` | unchanged, still displayed |
| `refreshing` | page 1 succeeds | `loaded` / `endOfFeed` | **replaced** |
| `refreshing` | page 1 fails | `failedNext` | unchanged |
| any | stale-generation result arrives | *no transition* | unchanged |

Two rows deserve their own note.

**Refresh enters `refreshing`, not either page-loading state.** `loadingFirst` renders a
full-screen spinner, and a refresh must not blank out a list the user is looking at
([BR-7](01-Specification.md#4-behaviour-rules)). `loadingNext` renders the pagination
footer, while the pull gesture already supplies its own indicator. The explicit state
keeps the old content visible without showing two loading indicators ([ADR-25](03-Architecture.md#adr-25--refresh-has-an-explicit-presentation-state)).

**A stale result is not a transition.** It is not an error, not a success, and not a cancellation the view needs to know about. It is discarded, and `state` is not touched — because by then `state` belongs to a newer load.

## 3. The trigger and the guard

The view reports each item appearance. The view model applies the configured trigger
window ([BR-3](01-Specification.md#4-behaviour-rules),
[ADR-06](03-Architecture.md#adr-06--the-trigger-is-the-last-row)):

```swift
ForEach(viewModel.itemViewStates) { item in
    CharacterRow(item: item)
        .onAppear {
            viewModel.itemDidAppear(item)
        }
}
```

The view-model guard is the whole mechanism:

```swift
static let prefetchDistance = 0
private let prefetchDistance: Int

func itemDidAppear(_ item: CharacterListItemViewState) {
    guard let appearedIndex = items.firstIndex(where: { $0.id == item.id }) else { return }
    let triggerIndex = max(0, items.count - prefetchDistance - 1)
    guard appearedIndex >= triggerIndex else { return }
    loadNextPageIfNeeded()
}

func loadNextPageIfNeeded() {
    guard case .loaded = state, let page = nextPage else { return }
    load(page: page, replacingAll: false)
}
```

Four things fall out of the trigger and guard, and each blocks a common bug.

**The prefetch policy is real, not documentary.** Production defaults to zero, so only
the last item is eligible. Tests inject a non-zero value and prove both sides of the
window. Raising the production constant changes the feel without editing List or Grid.

**Duplicate triggers cost nothing.** `onAppear` fires more than once for the same row — on first layout, on returning from the detail screen, on a bounce at the bottom of a scroll. Every one of those calls finds `state != .loaded` (the first call already moved it to `.loadingNext`) and returns. This is why there is no debounce, no timer and no `Task.sleep` anywhere in the project.

**The transition happens synchronously before the first `await`.** The view model is `@MainActor`, `loadNextPageIfNeeded()` is synchronous, and `load` sets `state = .loadingNext` before starting its task. There is no window in which two triggers can both pass the guard, and that is a property of the code, not a matter of timing luck.

**A failed state does not auto-retry.** `.failedNext` is not `.loaded`, so a trigger firing again while the error row is on screen does nothing. Without this, scrolling at the bottom of a failed feed would hammer the API in a loop — and it would only show up on a network that is broken rather than absent.

**SwiftUI task reappearance does not duplicate page 1.** `loadFirstPage()` also requires
`loadTask == nil`. Its `.task` caller is only an idempotent start signal; the retained
view model owns the page task across tab switches ([ADR-31](03-Architecture.md#adr-31--retained-tab-view-models-own-pagination-task-lifetime)).

## 4. Loading

```swift
private func load(
    page: Int,
    replacingAll: Bool,
    isRefresh: Bool,
    priority: TaskPriority
) {
    if isRefresh {
        state = .refreshing
    } else {
        state = replacingAll ? .loadingFirst : .loadingNext
    }

    let generation = self.generation
    loadTask = Task(priority: priority) { [service] in
        defer {
            if generation == self.generation { self.loadTask = nil }
        }
        do {
            let result = try await service.characters(
                page: page,
                filteredBy: requestFilter,
                matching: requestSearchTerm
            )
            guard generation == self.generation else { return }      // BR-8
            self.apply(result, replacingAll: replacingAll)
        } catch is CancellationError {
            // Superseded, not failed. The newer load owns the state.
        } catch let error as APIError {
            guard generation == self.generation else { return }      // BR-8
            self.state = self.items.isEmpty ? .failedFirst(error) : .failedNext(error)
        }
    }
}

private func apply(_ page: Page<Character>, replacingAll: Bool) {
    if replacingAll { items = page.items } else { items.append(contentsOf: page.items) }
    nextPage = page.nextPage
    state = page.nextPage == nil ? .endOfFeed : .loaded
}
```

`Task { }` inside a `@MainActor` type inherits main-actor isolation, so every state mutation above is already on the main actor with no hop and no `await MainActor.run`.
The work still happens off the main actor, because `service.characters(page:)` is `nonisolated` — the suspension hops away and back.
This is worth understanding rather than copying: the isolation of the awaited function decides where the work runs, not the isolation of the task that awaited it.

The task is unstructured and stored by the view model. It is intentionally not a child
of the SwiftUI `.task` that calls `loadFirstPage()`, so temporary view disappearance
does not discard retained tab work. The `defer` clears only the handle for its own
generation; an older cancelled task cannot erase the handle of a newer load.

`catch is CancellationError` comes **before** `catch let error as APIError`, and `CancellationError` is deliberately not an `APIError` case ([02-API-Contract, section 8](02-API-Contract.md#8-apierror)).
If cancellation were folded into the error enum, every pull-to-refresh would flash an error row on its way to succeeding.

## 5. Refresh

```swift
func refresh() async {
    loadTask?.cancel()
    generation += 1
    load(page: 1, replacingAll: true)
    await loadTask?.value
}
```

Four lines, three of which are load-bearing.

**`cancel()` first**, so an in-flight page stops as soon as it reaches a cancellation point — most usefully the `Task.checkCancellation()` before decoding ([02-API-Contract, section 9](02-API-Contract.md#9-request-pipeline)).

**`generation += 1` second**, because cancellation is cooperative and a request already past its last check will still deliver ([ADR-08](03-Architecture.md#adr-08--generation-counter-not-cancellation-alone)). The counter is what actually guarantees the old result cannot win.

**`await loadTask?.value` last**, because `.refreshable` keeps its spinner up until the closure returns. Without the await, the pull indicator vanishes instantly and the user sees nothing happen.

Note what refresh does **not** do: it does not clear `items`, does not reset `nextPage`, and does not touch the image cache.

`nextPage` is left alone on purpose.
If the refresh succeeds, `apply(replacingAll: true)` overwrites it from the new page 1 anyway.
If the refresh fails, the cursor still points where it did, the old list is still on screen, and Retry continues the feed from where it was rather than restarting it.
Restarting the feed because a refresh failed would discard pages the user scrolled through, for no reason connected to what they asked for — and pulling again is right there if a restart is what they wanted.

The image cache is untouched because refreshing the *list* says nothing about the *avatars*, and most of them will be the same characters. Clearing it would turn a cheap gesture into a full re-download.

## 6. Retry

```swift
func retry() {
    switch state {
    case .failedFirst:
        guard let page = nextPage else { return }
        load(page: page, replacingAll: true, isRefresh: false, priority: .userInitiated)
    case .failedNext:
        guard let page = nextPage else { return }
        load(page: page, replacingAll: false, isRefresh: false, priority: .utility)
    case .loadingFirst, .loaded, .loadingNext, .refreshing, .noResults, .endOfFeed:
        break
    }
}
```

The `switch` is exhaustive with no `default`, so adding a state to the enum becomes a compile error here rather than a silently unhandled case.

Both Character failure states re-request `nextPage`, which — for ordinary first- and
next-page failures — is still the page that failed. A first-page retry replaces the
empty feed and restores `.loadingFirst`; a later-page retry appends and restores
`.loadingNext`.

The documented exception is a failed Character refresh: refresh requested page 1 but
preserved the old cursor, so Retry continues that cursor rather than repeating page 1.
Episodes retains `.refresh` as its failed operation kind and therefore retries page 1.
This intentional comparison is [BR-6](01-Specification.md#4-behaviour-rules) and
[ADR-26](03-Architecture.md#adr-26--episodes-separates-load-intent-from-presentation-state).

No automatic retry, no backoff, no attempt counter.
Automatic retry would put a timing dimension into every test that touches a failure, and it hides from the user the one piece of information they can act on: that the network is not working.

## 7. Task priorities

| Load | Priority | Why |
|---|---|---|
| First page | `.userInitiated` | the user is looking at a blank screen |
| Next page | `.utility` | speculative work below the fold |
| Refresh | `.userInitiated` | the user is holding a gesture open |
| Image download | `.utility` | never blocks anything the user is waiting on |

These are not decoration.
On a device under load, a `.utility` prefetch yielding to a `.userInitiated` refresh is exactly the behaviour that keeps a pull gesture feeling immediate.

## 8. Race scenarios

Every row here is a test case in [06-Testing, section 4](06-Testing.md#4-pagination-test-cases).

| # | Scenario | Expected outcome |
|---|---|---|
| 1 | `onAppear` fires three times for the last row before any response arrives | one request; calls 2 and 3 fail the guard |
| 2 | Returning from the detail screen re-fires `onAppear` on the last row while `.loaded` | one request — this one is legitimate and *should* load |
| 3 | Refresh while page 3 is in flight; page 3 then succeeds | page 3's result discarded; list shows the refreshed page 1 only |
| 4 | Refresh while page 3 is in flight; page 3 arrives *before* page 1 | still discarded — the generation check does not depend on arrival order |
| 5 | Refresh while page 3 is in flight; the refresh itself fails | `.failedNext`; `items` and `nextPage` both unchanged; the old list stays |
| 6 | Two pull-to-refreshes in quick succession | the first is superseded and discarded; only the second's result is applied |
| 7 | Page 4 fails, trigger fires again while `.failedNext` | no request ([section 3](#3-the-trigger-and-the-guard)) |
| 8 | Page 4 fails, user taps Retry | page 4 requested again — not page 5 |
| 9 | Last page arrives with `nextPage == nil`, trigger fires again | no request; `.endOfFeed`; no spinner |
| 10 | Feed is exactly one page | `loadingFirst` → `endOfFeed` directly; `.loaded` is never entered |
| 11 | Page 1 fails, Retry succeeds | `failedFirst` → `loadingFirst` → `loaded` |
| 12 | Switch tabs while a first or next page is in flight, then return | retained view-model task continues; reappearance starts no duplicate request; completion is visible on return |

Row 4 is the one that justifies the generation counter existing at all.
Anyone can make the common case work by cancelling; row 4 is what cancellation alone cannot fix.

Row 10 is the cheap test that catches an off-by-one in the transition table, where `endOfFeed` is only reachable via `loaded`.

## 9. Deliberately absent

Listed because each of these is what a paginated list usually accumulates, and each is unnecessary once the guard is right.

- **No debounce, throttle, or `Task.sleep` for pagination triggers.** The guard makes
  repeated row-appearance triggers free. Character name search is different: it
  deliberately debounces user typing for two seconds before replacing the feed; see
  [ADR-28](03-Architecture.md#adr-28--character-name-search-debounces-in-the-view-model).
- **No prefetch queue and no more than one in-flight page.** A second concurrent page would need ordering logic to append correctly, and would buy nothing at this page size.
- **No `hasMore` boolean.** Derived from `nextPage` ([section 1](#1-the-state)).
- **No page-number arithmetic from `items.count`.** [BR-1](01-Specification.md#4-behaviour-rules): the server owns page size, and `items.count / 20` breaks the day it changes.
- **No scroll-offset maths.** The trigger is a row appearing, not a content offset — offsets differ per device and per dynamic type setting.
