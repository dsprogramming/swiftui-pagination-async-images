# Technical architecture

## 1. Platform

| Setting | Value | Where |
|---|---|---|
| Marketing version | 0.1 | target-level `MARKETING_VERSION` ([ADR-33](#adr-33--the-public-educational-sample-uses-mit-and-version-01)) |
| Deployment target | iOS 18.0 | project-level `IPHONEOS_DEPLOYMENT_TARGET` |
| Swift version | 6.0 | project-level `SWIFT_VERSION` |
| Strict concurrency | `complete` | project-level `SWIFT_STRICT_CONCURRENCY` |
| Default actor isolation | `nonisolated` | project-level `SWIFT_DEFAULT_ACTOR_ISOLATION` ([ADR-10](#adr-10--default-actor-isolation-is-nonisolated)) |
| Compiler warnings | errors | project-level Swift and GCC warning-as-error settings |
| Dependencies | none | [ADR-03](#adr-03--no-asyncimage-no-third-party-libraries) |

Language settings live at the **project** level, and target-level overrides are deleted.
One setting, one place it is declared.

## 2. Layers and folder structure

One target, wired as a file-system synchronized group.
Folders are the only expression of layering ([ADR-13](#adr-13--one-target-folders-as-layers)).

```
PaginationAndAsyncImages/
  App/
    PaginationAndAsyncImagesApp.swift
    CompositionRoot.swift
    LaunchArgumentCharacterService.swift
    LaunchArgumentEpisodeService.swift
    TabBarAccessibilityIdentifierInstaller.swift
  Networking/
    Endpoint.swift
    APIClient.swift
    APIError.swift
  Model/
    Page.swift
    PaginationCursor.swift
  Characters/
    Model/          Character.swift, Place.swift, Status.swift
    Service/Character/
                    CharacterService.swift, RemoteCharacterService.swift,
                    CharacterDTO.swift, CharacterPageDTO.swift
    List/           CharacterListViewModel.swift, CharacterListView.swift,
                    CharacterListItemViewState.swift, CharacterListLayout.swift,
                    CharacterListLayoutPreferenceStore.swift,
                    UserDefaultsCharacterListLayoutPreferenceStore.swift,
                    CharacterFavoriteStore.swift,
                    UserDefaultsCharacterFavoriteStore.swift,
                    CharacterListViewStateFactory.swift,
                    CharacterRow.swift, CharacterGridCard.swift, CharacterListState.swift
    Detail/         CharacterDetailView.swift
  Episodes/
    Model/          Episode.swift
    Service/        EpisodeService.swift, RemoteEpisodeService.swift,
                    EpisodeDTO.swift, EpisodePageDTO.swift
    List/           EpisodeListView.swift, EpisodeListViewModel.swift,
                    EpisodeListItemViewState.swift, EpisodeListState.swift,
                    EpisodeRow.swift
  Images/
    CacheKey.swift
    ImageMemoryCache.swift
    ImageLoader.swift
    RemoteImage.swift
  DesignSystem/
    ErrorStateView.swift
    ErrorMessageFactory.swift
    FavoriteButton.swift
    LoadingFooter.swift
    NoResultsView.swift
```

`Images/` sits at the top level rather than inside `Characters/` on purpose.
It knows nothing about characters, and the day a second feature needs a remote image it must not have to reach into another feature's folder to get one.
That is not hypothetical scaling talk — it is the test of whether the loader was written as a general capability or as a list detail.

## 3. Dependency rules

```
App ──▶ everything (it is the composition root, and only it may know everything)
Characters/List, Characters/Detail ──▶ Characters/Model, Images, DesignSystem, Networking
Episodes/List ──▶ Episodes/Model, DesignSystem, Networking
Characters/Service ──▶ Characters/Model, Model, Networking
Episodes/Service ──▶ Episodes/Model, Model, Networking
Networking ──▶ Foundation, OSLog
Images ──▶ Foundation, UIKit (for UIImage), SwiftUI (RemoteImage only), OSLog
Characters/Model ──▶ Foundation only
Episodes/Model, Model ──▶ Foundation only
```

Rules that hold without exception:

- **`Networking/` never mentions a feature model.** It knows about requests, responses, statuses and errors. If `Character` or `Episode` appears there, the layer has stopped being reusable and has become a spelling of the feature.
- **Model folders import `Foundation` and nothing else.** No `SwiftUI`, no `UIKit`, no `URLSession`.
- **`Images/` never mentions a character.** Same argument as above, one folder over.
- **A DTO never leaves its feature's `Service/` folder.** See [02-API-Contract, section 10](02-API-Contract.md#10-what-never-crosses-this-boundary).
- **A view never talks to a service.** Views talk to a view model; the view model talks to the service.

With one target the compiler enforces none of this, which remains a real cost and is
recorded as [technical debt](07-Development-Plan.md#technical-debt-registry). The
canonical unit suite now mechanically checks the most important folder rules: model
imports, feature-free Networking and Images layers, DTO confinement, and the
view/service boundary. See [ADR-32](#adr-32--one-target-is-retained-with-executable-boundary-guards).

## 4. Dependency injection

Constructor injection everywhere, one composition root, no framework, no singletons, no service locator.

```
PaginationAndAsyncImagesApp
  └─ CompositionRoot
       ├─ URLSession (configured)
       ├─ APIClient(session:)
       ├─ RemoteCharacterService(client:)      ──▶ injected into CharacterListViewModel
       ├─ RemoteEpisodeService(client:)        ──▶ injected into EpisodeListViewModel
       └─ ImageLoader(session:cache:)          ──▶ injected into the view tree
```

`ImageLoader` is the one thing shared across the whole app, and it is the one thing that would be a singleton in a lazier design.
It is not.
It is created once in the composition root and passed down through `@Environment`, which is the SwiftUI-shaped way to inject something that genuinely is app-wide.
The difference matters in tests: a singleton cannot be replaced per test, an environment value can.

`@Environment` is permitted for exactly two things: the `ImageLoader`, and system values (`\.dismiss`, `\.colorScheme`, dynamic type).
It is not a general dependency channel — a view model is never fetched from the environment.

## 5. Concurrency contract

This is a concurrency project, so the isolation of every type is a stated decision rather than a default.

| Type | Isolation | Why |
|---|---|---|
| `CharacterListViewModel` | `@MainActor @Observable` | it *is* UI state; making it anything else buys a hop and costs correctness |
| `CharacterFavoriteStore` | `@MainActor` | it reads and writes local preference data while assembling and changing UI state |
| `EpisodeListViewModel` | `@MainActor @Observable` | its derived presentation state and operation phase must change atomically with its items and cursor |
| `RemoteCharacterService`, `RemoteEpisodeService` | `nonisolated`, `Sendable` | must be callable from anywhere, must not hop to main |
| `APIClient` | `nonisolated`, `Sendable` | same |
| `ImageLoader` | `actor` | it owns mutable state (the in-flight table and its reference counts) touched from many tasks |
| `ImageMemoryCache` | `Sendable` final class | `NSCache` is already thread-safe; wrapping it in an actor would add hops for no invariant |
| `Character`, `Episode`, `Page<T>`, `APIError` | value types, `Sendable` | trivially so |

Rules:

- **Decoding never runs on the main actor.** `JSONDecoder` on a 20-item page is not free, and it is exactly the work that produces a scroll hitch if it lands on the wrong thread.
- **Image decoding never runs on the main actor.** `byPreparingForDisplay()` is the expensive part, and doing it lazily at draw time on the main thread is the classic cause of scroll stutter.
- **Task priorities are chosen, not defaulted.** `.utility` for the next page; `.userInitiated` for pull-to-refresh and for the first page. A user waiting on a pull gesture is not the same as a prefetch happening below the fold.
- **Cancellation is cooperative and therefore not sufficient on its own.** Every place that relies on a request stopping also has a way to recognise and discard a result that arrives anyway — see [ADR-08](#adr-08--generation-counter-not-cancellation-alone).
- **Pagination task lifetime follows the retained view model, not temporary SwiftUI
  visibility.** Tab switches and Character detail pushes keep page work alive; only a
  superseding feature operation cancels it — see [ADR-31](#adr-31--retained-tab-view-models-own-pagination-task-lifetime).

## 6. Presentation

`@Observable` view model plus SwiftUI views. No Combine, no `ObservableObject`, no `@Published` ([ADR-02](#adr-02--observable-view-model-not-combine)).

The list screen's state is one enum, not a handful of independent booleans:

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

Independent booleans permit states that must not exist — `isLoading && hasError`, `isEmpty && endOfFeed && !isLoading` — and every one of those is a bug waiting for a slow network to find it.
One enum makes them unrepresentable, and makes the view a `switch` with no `default`.

`items` stays a separate stored property rather than an associated value, because it survives every state transition except a completed refresh.
Folding it into the enum would mean re-attaching the same array to each case, and would make [BR-5](01-Specification.md#4-behaviour-rules) ("keep loaded pages on failure") a thing you have to remember rather than a thing that just happens.

The transitions are in [04-Pagination, section 2](04-Pagination.md#2-state-and-transitions).

The Episode list deliberately models the same behavior differently. Its private
`LoadKind` records whether an operation is the first page, next page, or refresh, while
its private `Phase` records the operation lifecycle. `EpisodeListState` is a computed
presentation projection of that internal state. This comparison is intentional and is
recorded in [ADR-26](#adr-26--episodes-separates-load-intent-from-presentation-state).

## 7. What each part trains

Stated explicitly, because this is the point of the project and it is worth being able to check that the point is being served.

| Part | Technique |
|---|---|
| `CharacterListViewModel` | a single source of truth; guards instead of debounce; generation counters |
| `EpisodeListViewModel` | operation intent separated from derived presentation state; retrying the exact failed operation |
| `CharacterListView` | `.task`, `.refreshable`, `onAppear`-driven triggers, `List` performance |
| `ImageLoader` | actor isolation, unstructured tasks, `withTaskCancellationHandler`, reference counting |
| `RemoteImage` | `.task(id:)`, cancellation on identity change, transitions |
| `APIClient` | `URLComponents`, typed throws, `Task.checkCancellation`, off-main decoding |
| `RemoteCharacterService` | DTO/model boundary, lenient vs. strict decoding |

## 8. Engineering quality standards

Follows from [the quality bar](01-Specification.md#11-code-quality-bar--the-base-requirement).

**Warnings.** Swift and Clang/GCC warnings are errors in both configurations, and the
source builds with zero app or concurrency diagnostics. Xcode 26.5's
`appintentsmetadataprocessor` still emits “Metadata extraction skipped” for an app that
does not link App Intents. Its installed `--quiet-warnings` option does not suppress
that message. Adding an unused framework dependency merely to silence the tool was
rejected.

The iOS 26.5 simulator UI-test run also reports that Xcode's debugger version store has
no debugger version even though the standard shared scheme selects the installed LLDB,
and the runtime reports `UIAccessibilityLoaderWebShared` in both its WebCore and WebKit
accessibility bundles. Both bundle binaries are inside the installed simulator runtime;
neither is linked or copied by this project. Editing the system runtime or weakening the
standard debugger configuration would be an unsafe attempt to hide external diagnostics.
All three messages are recorded in the completion audit until their Xcode/runtime owners
fix them.

**Banned constructs.** `print`, `TODO`, `FIXME`, force unwrap, force try, force cast,
commented-out code, and `AsyncImage`. A repository-policy test scans all Swift source
for these constructs. `try?` is allowed only where discarding the error is documented
in a comment.

**Strings.** Every user-facing string lives in `Localizable.xcstrings`. No displayed literal in code, including error copy and accessibility labels. Created at step 0, even while empty.

**Logging.** `os.Logger` with one subsystem and exactly the categories `networking`,
`images`, and `pagination`; the repository-policy test pins that set. Two things are
always logged: a `.decoding` error (the contract broke) and an image download that
finished after its last observer left (proof the reference counting is behaving).
Nothing that identifies a user is logged.

**Accessibility.** Every Character row or grid card combines name, species, and status
into one accessibility label; every Episode row combines episode code, title, and air
date. Rows and runtime tab buttons carry stable `accessibilityIdentifier` values for UI
automation. Images have `.accessibilityHidden(true)` where the containing label already
describes their content. Favorite controls expose localized add/remove labels, empty- or
filled-star values, the selected trait, and stable identifiers scoped to list, grid, or
detail presentation. Dynamic Type is honoured: no fixed row heights.

**Documentation comments.** Required wherever the contract is not obvious from the signature. In this project that specifically means: `Status`'s lenient decoding, `ImageLoader`'s cancellation semantics, the generation counter, and the ordering inside `APIClient.send`. Not required on `Character.name`.

**Commits.** One step, one commit, prefixed `step-NN:`. The message explains **why**, not what — the diff already says what.

## 9. Architecture Decision Records

### ADR-01 — Minimum iOS 18.0

`@Observable` requires iOS 17.0, which is the floor for dropping Combine.
18.0 is chosen because 17.0 offers nothing 18.0 lacks, while 18.0 adds things this architecture uses directly: `@Entry` for environment values without `EnvironmentKey` boilerplate, `@Previewable` for stateful previews in one line, and the modern `TabView`/`Tab` API should a second screen area ever appear.

As of mid-2026, iOS 18 is two releases back and device coverage is effectively complete, so there is no product reason to reach for 17.0.

Set at step 0 at project level, and pinned by a test that reads `MinimumOSVersion` out of the built bundle — the Xcode template substitutes the current SDK version, so this regresses on tool updates and is otherwise noticed only on a user's device.

### ADR-02 — `@Observable` view model, not Combine

Rejected: `ObservableObject` + `@Published`, and any use of Combine.

`@Observable` tracks reads at the property level, so a view re-renders only for the properties it actually read.
With `ObservableObject`, any `@Published` change invalidates every observing view — which on a list screen that updates `state` on every page load is precisely the wrong default.

Combine additionally brings a second, older concurrency model into a project whose entire subject is the newer one.

### ADR-03 — No `AsyncImage`, no third-party libraries

`AsyncImage` does the thing this project exists to practise, and does it without a shared cache or request deduplication anyway.
Kingfisher, Nuke and SDWebImage do it better than this project will, and that is not the point either.

Enforced by [BR-13](01-Specification.md#4-behaviour-rules) and by a test that scans the source tree for the string.
A rule this easy to break by autocomplete deserves a test rather than a good intention.

### ADR-04 — DTOs separate from models

Wire types and app types are separate, and mapping happens only in `RemoteCharacterService`.
Justification and the field-by-field table: [02-API-Contract, section 4](02-API-Contract.md#4-dtos-and-models).

Note that `docs/spec.md` gives `snake_case` as the reason, and that reason does not hold for this API.
The split stands on the other three: `String` → `URL`, `String` → `Status`, and four unused fields dropped.

### ADR-05 — The cursor is an `Int`, not a URL

`info.next` is parsed into `nextPage: Int?` rather than carried as an opaque URL.
Full reasoning, cost, and the guard against silent truncation: [02-API-Contract, section 3](02-API-Contract.md#3-the-cursor-infonext-becomes-nextpage-int).

### ADR-06 — The trigger is the last row

**Diverges from `docs/spec.md`**, which specifies the fifth-from-last row.

Decision: the next page is requested when the **last** row appears.

**Why.** The mechanism being practised is the guard, not the prefetch distance.
Triggering on the last row makes the whole cycle observable: the spinner appears, the request goes out, rows arrive.
With a five-row lead the feed looks seamless, which is better product behaviour and worse for seeing whether the thing works.

**Cost, stated plainly.** The loading footer is visible at every page boundary, and on a slow connection the list will stall at the bottom where a prefetching implementation would not.
This is a real regression in feel, accepted deliberately.

**How it is bounded.** The distance is a named view-model policy, not a literal buried
in either layout:

```swift
static let prefetchDistance = 0   // rows from the end; 0 == the last row
```

The view model accepts the distance as an initializer input whose production default is
that constant. Tests inject a non-zero distance to prove that items inside the window
trigger and items outside it do not. Changing production feel is therefore one constant
edit without changing SwiftUI or invalidating the mechanism test.

### ADR-07 — Reference-counted image cancellation

**Diverges from `docs/spec.md`**, which says that cancelling at the cell level must not cancel the shared download, so the bytes still land in the cache.

Decision: `ImageLoader` counts observers per in-flight download and cancels the download when the count reaches zero.

**Why.** The spec's version is the easier design and the better product behaviour, and it practises less.
"Detach the work from the caller" is one idea. Reference-counted cancellation is that idea plus `withTaskCancellationHandler`, plus teardown that is correct when a new observer arrives during it — which is the genuinely hard part and the reason [05-Image-Loading](05-Image-Loading.md) exists as its own document.

**Cost.** Scrolling fast past a row throws away a download that may have been nearly complete, and scrolling back starts it over.
On a slow connection, fast scrolling can mean an image is started and abandoned several times.
The memory cache absorbs none of this, because nothing was ever written to it.

**What this rules out.** The optimisation of "cancel, but keep partial bytes" is not attempted. `URLSession`'s resume-data API applies to download tasks, and adding it here would trade the exercise for plumbing.

**The correctness condition.** Reaching zero observers must cancel *and* remove the entry within a single actor-isolated step, and the entry must carry an identity so a dying task's teardown cannot remove a newer entry filed under the same key.
Both are specified in [05-Image-Loading, section 4](05-Image-Loading.md#4-reference-counted-cancellation) and both have tests.

### ADR-08 — Generation counter, not cancellation alone

Cancellation in Swift is cooperative: `task.cancel()` sets a flag, and a request already past its last cancellation check will still deliver its result.

So `refresh()` does not merely cancel.
It increments a generation counter, and every completion compares the generation it was started under against the current one, discarding itself on mismatch.

Rejected alternative: awaiting the cancelled task before starting the new load.
That makes refresh as slow as the request it is replacing, which is the opposite of what the gesture promises.

This is [BR-8](01-Specification.md#4-behaviour-rules), and it has a test that fails if the comparison is removed — a fake service that returns page 3 *after* a refresh has already produced page 1.

### ADR-09 — Memory-only image cache, with explicit bounds

Disk caching is [out of scope for the current version](01-Specification.md#6-explicitly-out-of-scope-for-the-current-version).

But memory-only is not the same as unbounded, and this is where the [quality bar](01-Specification.md#11-code-quality-bar--the-base-requirement) bites: "it's only a demo" justifies dropping the disk layer, and does not justify an `NSCache` with default limits.

`countLimit = 100`, `totalCostLimit = 100 MB`, cost = decoded byte count, emptied on `didReceiveMemoryWarningNotification`.
Numbers and their derivation: [05-Image-Loading, section 3](05-Image-Loading.md#3-the-memory-cache).

Rejected: relying on `NSCache`'s automatic eviction alone. It works, and it makes the policy invisible and untestable. A policy nobody can state is a policy nobody can review.

### ADR-10 — Default actor isolation is `nonisolated`

`SWIFT_DEFAULT_ACTOR_ISOLATION` is set to `nonisolated` at project level.

The Xcode template sets `MainActor`.
Under that setting, `RemoteCharacterService` and `APIClient` would become implicitly main-actor-isolated, and JSON decoding — the thing [section 5](#5-concurrency-contract) specifically requires to stay off the main actor — would quietly run on it.
The app would still work, the warnings would still be zero, and the exercise would be silently defeated.

Isolation is opted into here, per type, with a reason.

### ADR-11 — Swift Testing for unit tests, XCTest for UI

`@Test`, `#expect`, parameterised tests via `arguments:`, and suites as plain structs with no `setUp`/`tearDown` ceremony.
Parameterisation matters here specifically: the cache-key normalisation cases and the pagination race table are both naturally tables, and a table of cases should be a table in the code.

XCTest for UI tests only, because Swift Testing does not cover them.

### ADR-12 — `URLProtocol` stub, not a mocked `URLSession`

The network layer is tested by registering a custom `URLProtocol` on an ephemeral `URLSessionConfiguration` that returns canned responses.

Rejected: a `URLSessionProtocol` abstraction with a fake implementation.
That approach tests that the code calls the abstraction, not that it handles a real HTTP response — it stubs out precisely the status-code handling and `URLError` production that [section 9 of the API contract](02-API-Contract.md#9-request-pipeline) is about.
With `URLProtocol`, `URLSession` itself is in the test, and only the transport underneath it is replaced.

### ADR-13 — One target, folders as layers

No SPM modules, no second target beyond the two test targets.

Honest accounting: this contradicts the [quality bar](01-Specification.md#11-code-quality-bar--the-base-requirement), because the compiler enforces none of the [dependency rules](#3-dependency-rules).

It was accepted for v1 on grounds that do not apply to a larger project.
At that decision point the app was roughly fifteen types across four folders; the module
boundaries would each have contained two or three files, and the `public` annotations
required to make them talk would have added more noise than the boundaries removed.
At larger scale this trade flips and module extraction becomes mandatory; this sample
does not reach that point.

Recorded as row 1 of the [technical debt registry](07-Development-Plan.md#technical-debt-registry).
The original second-feature trigger was reached by Episodes; the resulting re-evaluation
and current, narrower extraction triggers are recorded in [ADR-32](#adr-32--one-target-is-retained-with-executable-boundary-guards).

### ADR-14 — Constructor injection, one composition root, no framework

No DI container, no property-wrapper resolution, no singletons.
Every dependency arrives through an initialiser, and the graph is assembled in exactly one file.

`ImageLoader` reaches the view tree through `@Environment` rather than through initialisers, because threading one object through six view initialisers is boilerplate that expresses nothing.
That is the only exception, it is app-wide by nature, and it is still constructed in the composition root — which is what keeps it replaceable in tests.

### ADR-15 — Build the `URLProtocol` test seam with the networking boundary

`StubURLProtocol` is implemented in step 2 alongside `APIClient`, rather than in step 3 alongside `RemoteCharacterService`.

The API client's status, transport, and cancellation contracts need a real `URLSession` backed by this seam to be tested before the client becomes a dependency of the character service. Deferring the stub would force step 2 to either lack required tests or duplicate a disposable test transport.

The stub retains all three planned capabilities — request counting, gated responses, and `stopLoading()` recording — so image-loader tests can use the same deterministic seam later without changing its contract. Step 3 only registers and consumes the already-established seam.

### ADR-16 — `CharacterService` preserves cancellation

`CharacterService.characters(page:)` uses untyped `throws`, despite its recoverable
failure set being `APIError`.

Swift typed throws can express only one error type. Declaring `throws(APIError)` would
therefore require cancellation to be wrapped in `APIError`, contradicting the contract
that `CancellationError` remains control flow and never reaches an error slot. The
service instead propagates `APIError` for recoverable failures and `CancellationError`
unchanged. Consumers catch cancellation first, then handle `APIError` exhaustively.

### ADR-17 — Episodes starts with a localized placeholder boundary

Step 15 introduces the two-tab shell before the Episodes API boundary is implemented in
Step 18.

The Episodes tab owns a dedicated view boundary. Until Step 18, that view displays only
a localized Episodes title. It creates no episode model, DTO, service, view model,
network request, or pagination state.

This keeps incomplete Episodes concerns separate from the Characters feature while
making the future composition boundary explicit.

Status: historical transition completed by Steps 18–19. The placeholder no longer
exists; the dedicated boundary now hosts the Episode service, view model, and list.

### ADR-18 — Character list presentation state lives in the view model

`CharacterListViewModel` owns the selected list layout, status filter, and name search
text. The view renders that state and forwards user intent through view-model actions;
it does not contain feature-state transitions, request logic, or query policy. The view
may derive transient, container-size-dependent layout geometry.

The view model is already the Character tab's `@MainActor @Observable` single source
of truth and is retained by `CompositionRoot` while tabs switch. Keeping the selected
List/Grid mode there makes its persistence explicit and lets unit tests verify mode
changes without needing to inspect a SwiftUI view hierarchy. Width-dependent grid
columns are ephemeral view layout derived from the available content width, not view
model state.

Rejected: `@State` in `CharacterListView` for the durable selected mode. It is smaller
initially, but hides durable tab state in the rendering layer and leaves later filtering
behaviour split across the view and its view model. The view may derive transient grid
geometry from its container size.

### ADR-19 — Character layout is selected from a toolbar menu

The Character list exposes its list and grid choices through a localized toolbar menu.
The control is compact, accessible, and leaves room for the status filter planned in
Step 17.

The view renders the control from `CharacterListViewModel.layout` and forwards the
selected value to `selectLayout(_:)`. It owns no layout state or transition logic.

Rejected: an always-visible segmented control. It would compete with the navigation
title and future filter controls for limited vertical space.

### ADR-20 — Character list layouts share a presentation state

`CharacterRow` and `CharacterGridCard` render one `CharacterListItemViewState` type.
The view state carries the display-ready name, species, localized status text, image
URL, accessibility label and identifier, plus the `Character` needed for detail
navigation.

`CharacterListViewModel` maps domain characters into those view states. The two views
therefore differ only in layout; neither duplicates formatting or accessibility logic.

This pays off technical-debt registry row 9 for the Character list. A dedicated view
state is warranted now because two visual representations consume the same character
content.

### ADR-21 — Character detail hides the tab bar while pushed

`CharacterListView` owns a local `NavigationStack` path and derives tab-bar visibility
from whether that path is empty. The detail screen is a focused view of one character;
retaining tab navigation there would compete with the Back affordance and makes it too
easy to leave the detail flow accidentally.

The back action clears the path as the pop begins, allowing the tab bar to return within
the same transition. `CharacterDetailView` does not own a tab-bar modifier because its
preference would remain active until SwiftUI removes the destination after the pop.

The path stays as `@State` in the view: it is SwiftUI navigation-container mechanics,
not feature state, paging logic, or a durable user choice that belongs in the view model.

### ADR-22 — Persist only the character layout preference

The selected Character list layout is a durable user preference and will be restored
across app launches in Step 21. The decision is limited deliberately: the loaded feed,
pagination cursor, selected status filter, name search text, failures, refresh state,
and navigation path remain process-local.

This keeps a visual preference available without turning the feature into an offline
feed or adding durable state whose invalidation and migration are outside the exercise.

The persistence mechanism and its injection seam are decided in ADR-27.

### ADR-23 — A filtered first-page 404 means no results

The Rick and Morty API uses the same `404 {"error":"There is nothing here"}`
response for a query with no matching characters and for an out-of-range page. For a
selected character query, the first page has no cursor provenance and a 404 therefore
means the query has no matches. The character list presents an intentional no-results
state in that one case.

Every other 404 remains `APIError.unacceptableStatus` and is presented as a
recoverable error. In particular, later pages always come from the server's `info.next`
cursor, so a 404 there is unexpected rather than evidence of an empty feed.

This interpretation belongs in the presentation layer: `RemoteCharacterService`
continues to preserve HTTP semantics for all consumers, while
`CharacterListViewModel` has the page and selected-filter context needed to choose the
user-visible state.

### ADR-24 — Pagination primitives are shared models

`Page<T>` and the strict `info.next` parser serve both the Character and Episode remote
boundaries, so they live in the top-level `Model/` folder rather than in either feature.
They contain no presentation or resource-specific policy: `Page<T>` is a value type and
`PaginationCursor` only turns the API cursor into the page number required for retry.

The feature-specific DTOs and service protocols remain within their respective
`Service/` folders. This shares an already-proven transport-neutral primitive while
keeping the feature orchestration separate for the comparison recorded in
[ADR-30](#adr-30--pagination-orchestration-remains-feature-specific).

### ADR-25 — Refresh has an explicit presentation state

`CharacterListState.refreshing` represents a first-page replacement request that keeps
the existing feed visible. It is distinct from `loadingNext`, which represents an
append request and renders the pagination footer. The pull-to-refresh control supplies
its own progress indicator, so `refreshing` renders the feed without that footer.

`replacingAll` remains an operation detail: it determines whether a successful page
replaces or appends items. It cannot choose the loading presentation because both an
initial load and a refresh replace items on success while requiring different UI.

Rejected: reusing `loadingNext` for refresh. That overloads a state named for fetching
the next page, obscures the state machine, and can show the pagination footer while the
refresh control is already displaying progress.

### ADR-26 — Episodes separates load intent from presentation state

`EpisodeListViewModel` uses two private enums. `LoadKind` identifies `.first`, `.next`,
or `.refresh` and owns whether success replaces or appends items plus the task priority.
`Phase` identifies `.initial`, `.idle`, `.loading(LoadKind)`, or
`.failed(APIError, LoadKind)`. The public `EpisodeListState` is derived from the phase,
cursor, and current display-ready items.

This removes the Boolean combinations used by the Character implementation: an Episode
load cannot accidentally claim both that it is a refresh and that it appends. Retaining
the failed `LoadKind` also makes Retry repeat the operation that failed. In particular,
a failed Episode refresh retries page 1, while the Character implementation retains its
older cursor-continuation behavior. The difference is intentional and independently
tested so Step 20 can compare real semantics rather than merely compare syntax.

The Episode view model stores only `[EpisodeListItemViewState]` as feed content. Each
view state is constructed once when a page arrives, so there is no second raw Episode
array that can diverge from what the view renders.

Rejected: extracting a generic paginator before the Episode implementation. Two
concrete, tested approaches supplied the evidence evaluated in
[ADR-30](#adr-30--pagination-orchestration-remains-feature-specific); extracting first
would have forced the features into one model before its tradeoffs were visible.

### ADR-27 — Layout restoration uses an injected `UserDefaults` store

`UserDefaultsCharacterListLayoutPreferenceStore` reads the selected layout from
`UserDefaults` and is created in `CompositionRoot`. It is injected into
`CharacterListViewModel`, which resolves the preference synchronously during
initialisation. A missing or invalid stored value resolves to the list layout.

The read occurs before SwiftUI renders `CharacterListView`, so the initial presentation
never briefly shows List before switching to Grid. The store persists only the selected
List/Grid mode; an adaptive Grid's current column count is derived at render time and is
not stored. The store and its protocol are `@MainActor`: preference access happens only
while assembling UI state, and no background work depends on it.

A layout change is written from `selectLayout(_:)` only. It does not reload, reset, or
otherwise change the feed, selected status filter, failures, refresh state, or
navigation path.

### ADR-28 — Character name search debounces in the view model

`CharacterListViewModel` owns the process-local search text and a separate cancellable
debounce task. Each edit cancels the previous debounce, then waits two seconds before
cancelling any active page load, advancing the generation, resetting pagination, and
requesting page 1 with the current name and status filter. A blank or whitespace-only
query omits the API's `name` parameter.

The view model receives the debounce suspension as a `@Sendable` async closure. Its
production default delegates to `Task.sleep` for the fixed two-second duration; unit
tests inject a controllable sleeper that records, cancels, and releases suspension
attempts explicitly. This refines the existing view-model-owned debounce decision
without introducing a clock into the service boundary or making tests wait on wall
time.

The debounce applies only to typing. Selecting a status filter cancels a pending
debounce and immediately reloads with the current name, as does pull-to-refresh. The
existing generation check prevents an older status/name response from overwriting the
new feed. Search text remains process-local: neither it nor its results are stored in
`UserDefaults`.

Rejected: debouncing in the view. That would put request timing and cancellation policy
in SwiftUI, where it cannot be exercised through the service seam and would duplicate
the view model's existing pagination coordination.

### ADR-29 — Favorite identifiers persist through an injected local store

Favorites are local presentation state. `CharacterFavoriteStore` exposes a set of
character identifiers and is injected into `CharacterListViewModel` from
`CompositionRoot`. Its `UserDefaults` implementation stores a sorted `[Int]` under one
dedicated key; it never serializes a `Character`, an API response, or any remote state.
The set is read during view-model initialization, so an already-favorited character
renders as selected on the first screen update after launch.

The view model owns the current identifier set and exposes `toggleFavorite` as its
mutation action. `CharacterListItemViewState.isFavorite` is a derived render snapshot:
the computed item-state array is recreated from the private Character array and the
private favorite-ID set, and is never stored as a second mutable source of truth. List,
grid, and detail controls call the same view-model action, and their images switch
between `star` and `star.fill`.

`CharacterRow` and `CharacterGridCard` own their complete visual composition, including
the favorite control. They receive `onSelect` and `onToggleFavorite` intent closures and
know nothing about navigation paths, stores, or view models. Their selection control
and favorite button are sibling interactive elements, avoiding a `Button` nested inside
a `NavigationLink` while keeping each component reusable in another presentation.

Each favorite control has a stable runtime identifier for its presentation and character
ID. It exposes `.isSelected` when favorited plus localized empty- and filled-star values,
so UI automation and assistive technology observe the same immediate state transition.

Step 23 also introduces presentation factories. `CharacterListViewStateFactory` maps
`Character` into the list's display-ready value state, while `ErrorMessageFactory`
maps `APIError` into localized copy. `APIError` no longer knows about UI strings, which
keeps the networking boundary reusable. The generic error factory lives in
`DesignSystem` because both Character and Episode presentations use it.

Rejected: a remote favorite endpoint or a server-backed state. The API contract has no
such resource, and this feature is intentionally local. Rejected: storing item view
states and mutating their favorite fields independently; that would duplicate the
identifier set and require synchronization between two mutable sources of truth.

### ADR-30 — Pagination orchestration remains feature-specific

The Character and Episode paginators share important invariants: each admits one load
at a time, advances its cursor only after success, discards superseded responses with a
generation token, preserves visible rows during refresh and later-page failure, and is
exercised through an injected service. Those stable, transport-neutral concepts are
already shared as `Page<Element>` and `PaginationCursor`.

Their orchestration semantics do not yet form one coherent abstraction. Characters
stores domain models and exposes a direct presentation state machine because status changes
and debounced name edits reset the feed. A failed Character refresh retains its prior
cursor and Retry continues from that cursor. Episodes stores display-ready row states
and uses private `LoadKind` and `Phase` values so Retry repeats the failed operation; a
failed refresh therefore retries page 1. Episodes has no query-reset behavior. These
differences are intentional and independently tested.

Decision: do not introduce a generic paginator. Factoring the current implementations
would require policy closures, mode flags, or a larger generic state surface for load
intent, storage mapping, query resets, failure presentation, and retry behavior. That
would relocate rather than remove meaningful complexity and would make the two state
machines harder to read and test.

Keep sharing only the proven primitives and service seams. Reassess extraction when a
third paginated feature establishes repeated operation semantics, or when Characters
and Episodes converge on the same retry, refresh, storage, and query-reset policies.

### ADR-31 — Retained tab view models own pagination task lifetime

The v1 pagination race table said that a page request was cancelled when its list view
disappeared. That is incompatible with the v2 root, where `CompositionRoot` retains one
view model per tab so loaded and in-flight state survives tab switches. SwiftUI's
`.task` on each list is therefore an idempotent start signal only; it does not await or
own the view model's unstructured page task, and its cancellation does not cancel that
page task.

Decision: Character and Episode page requests continue while their tab is inactive or
while Character detail is pushed. Returning to a tab may run the SwiftUI start task
again, but the view model must reject a duplicate first-page start. A request is
cancelled only when a newer operation supersedes it: refresh, Character filter/search
replacement, or another explicitly started load in the same feature. Generation checks
remain the authority that prevents a cancelled request from mutating newer state.

This lifetime is deliberately different from `RemoteImage`. An image request represents
one visible image observer, so `.task(id:)` cancellation releases that observer and may
cancel the shared download under ADR-07. A paginated feed request represents retained
tab state, not one rendered view instance.

Rejected: forwarding list-view disappearance into `loadTask.cancel()`. SwiftUI does not
distinguish a temporary tab switch from permanent removal at that boundary; cancelling
there would either discard useful work or require view-specific restart state and could
leave a retained feed stuck in a loading state.

### ADR-32 — One target is retained with executable boundary guards

ADR-13 originally named a second feature as the point to reconsider module extraction.
Episodes has now supplied that evidence. The app has two small features with one shared
network boundary, one shared pagination value, and one shared image capability, but no
independent library product, deployment unit, or separate ownership team. Splitting it
today would require making most cross-folder types `public` and maintaining package
manifests without yet reducing feature orchestration complexity.

Decision: retain the single app target for the completed two-feature learning project,
and pay off the review-only boundary gap with executable repository-policy tests. The
tests enforce Foundation-only model imports, prevent feature types from entering
Networking or Images, keep DTO names inside service folders, and prevent feature views
from referring to services or `APIClient`.

This does not make a folder equal to a compiler module: internal declarations remain
visible target-wide. The remaining limitation stays accepted in the technical-debt
registry. Reassess an SPM split when a third feature arrives, ownership becomes
multi-team, a component needs independent reuse, or the policy test catches a design
that access control should have made impossible.

### ADR-33 — The public educational sample uses MIT and version 0.1

The repository is intended to be published as a small educational source sample, not
as a production product or a claim of ownership over data returned by its public API.
Its licensing and release identity therefore need to be explicit before publication.

Decision: license the project source and documentation under the MIT License with
`Copyright (c) 2026 Oleksandr Abakumov`, and set the app and test targets' marketing
version to `0.1`. Replace the organization-shaped bundle prefix with the neutral sample
prefix `com.example.paginationandasyncimages`. Keep build number 1.

MIT is deliberately simple and permissive for a teaching repository: reuse,
modification, and redistribution are allowed while the copyright/license notice and
the no-warranty terms remain. The license does not grant rights to third-party names,
marks, or API data, so the public README states that boundary and disclaims affiliation.
Version 0.1 describes the public sample release; it does not reopen completed Steps
0–23 or imply App Store distribution readiness.

### ADR-34 — Grid columns adapt to available content width

The persisted Character layout preference remains a choice between List and Grid.
When Grid is selected, the number of columns is derived from the current available
content width: the layout fits as many cards as possible while keeping each card at or
above a minimum readable width. Rotation, iPad sizing, and window resizing can
therefore change the column count without changing the saved List/Grid choice.

The column count is transient presentation geometry. It is not added to the view model
or preference store, and a width change must not reload data or alter pagination,
filters, search, favorites, or navigation. The minimum card width is a named layout
constant and must be validated with the card content and supported Dynamic Type sizes
during Step 24.
