# Development plan and completion record

Steps 0–23 are complete. Step 24 is the next planned implementation. This remains the
single source of truth for how each step was implemented, the final verification
evidence, and accepted technical debt.

---

## Starting a new session

Start Codex from the repository root. `AGENTS.md` defines the documentation routing and the one-step implementation workflow.

```text
Implement the next development-plan step.
```

Working rules:

1. **One step at a time.** Do not run ahead, even when the next step looks trivial.
2. **Tests belong to the same step as the code.** A step with no green tests is not finished.
3. The test tables in [06-Testing.md](06-Testing.md) are already written. For steps with a pure, testable core — 1, 2, 8, and the cursor parsing in 3 — write the tests first.
4. Every step ends with a build carrying zero warnings under Swift 6 strict concurrency.
5. If a step needs a decision the documentation does not cover, that decision is recorded as a new ADR in [03-Architecture.md](03-Architecture.md) before it is implemented — not left in the chat.
6. English only, everywhere ([AGENTS.md](../AGENTS.md#working-language)).

## The quality bar

Applies at every step without exception: **code at the level of a Senior iOS Engineer in production on a large product with a large team.**
Statement and consequences: [01-Specification, section 1.1](01-Specification.md#11-code-quality-bar--the-base-requirement).
Concrete standards: [03-Architecture, section 8](03-Architecture.md#8-engineering-quality-standards).

"It's only a learning project" is not grounds to simplify an implementation.
It is grounds to cut feature scope — and then the cut is written into [section 6 of the specification](01-Specification.md#6-explicitly-out-of-scope-for-the-current-version).

## Definition of Done

A step is finished only when **every** item holds.
This is not ceremony: each line corresponds to one class of problem that otherwise accumulates unnoticed.

- The step's functionality is complete — no stubs, no commented-out code.
- The step's tests are written and green, and each new rule has a test that fails when the rule is removed.
- The build carries zero warnings under Swift 6 strict concurrency.
- No `print`, `TODO`, `FIXME`, force unwrap, force try, force cast.
- Every user-facing string is in the String Catalog, not in code.
- Docstrings wherever the contract is not obvious from the signature — invariants, isolation, ordering that matters.
- Any new architectural decision is recorded as an ADR **before** it is implemented.
- Any deliberate simplification is entered in the [technical debt registry](#technical-debt-registry).
- One commit prefixed `step-NN:`, whose message explains **why**, not what.

## Final completion audit — 2026-08-09

**Status: genuinely complete within the maintained current-version scope.** Every
maintained document and every production, unit-test, test-support, and UI-test source
file was re-read. Steps 0–23 were checked against their implementations and tests rather
than accepted from their checkboxes. No unchecked implementation item or unresolved
temporary deferral remains.

Verification started with a successful canonical clean, followed by the exact commands
from `AGENTS.md`:

- the canonical build succeeded with Swift and Clang warnings treated as errors;
- Swift Testing passed **138 tests in 26 suites**;
- XCTest passed all **12 offline UI tests**;
- the combined result is **150 tests, zero failures**;
- no app-source, compiler, or Swift concurrency warning was emitted.

Three external Xcode 26.5/iOS 26.5 diagnostics remain and are not project defects:

1. `appintentsmetadataprocessor` says metadata extraction was skipped because the app
   does not depend on App Intents. The installed quiet-warning flag and the documented
   metadata-generation setting do not suppress it; adding an unused framework would
   violate the dependency and unused-code policies.
2. UI launches say Xcode's debugger version store has no debugger version despite the
   standard scheme selecting the installed LLDB 2100.0.17.108. Tests launch and pass;
   weakening the scheme to hide an Xcode store diagnostic is not a safe project fix.
3. The simulator reports the same accessibility loader class in its WebCore and WebKit
   bundles. Both binaries belong to the installed iOS 26.5 runtime, outside the project;
   modifying or deleting runtime files is not an acceptable remediation.

`RepositoryPolicyTests` now guards localization-key use, static displayed/accessibility
strings, banned constructs, dependency and DTO boundaries, logger categories,
warnings-as-errors settings, and fixture-service selection for every test action. The
technical-debt registry below is the authoritative list of deliberate limitations that
remain; no out-of-scope feature was partially introduced.

## Public-release snapshot audit — 2026-08-10

**Status: version 0.1 is complete as a manually published educational source
snapshot.** ADR-33 records the selected MIT license, public release version, and neutral
sample identifier. The root README identifies the project as an educational sample,
describes the repository's Codex agents, settings, rules, hooks, skills, tools, and
verification, and provides a linked tree for every project document.

The tracked release snapshot was checked for private affiliations, local absolute paths,
personal email addresses, common credential/token patterns, private keys, signing
material, environment files, and tracked Xcode user data. No such material remains in
the snapshot. Public platform, tool, and API names remain only where needed to explain
dependencies, commands, and the educational data source. The ignore policy now excludes
common local credentials and signing artifacts before they can be staged accidentally.

The complete offline verification workflow passed after the release metadata changes:

- 30 Codex hook, rule, skill, and warning-policy tests passed;
- the focused fixture-service and repository-policy gate passed all 7 tests;
- the canonical build succeeded with warnings treated as errors;
- Swift Testing passed **139 tests in 26 suites**;
- XCTest passed all **12 offline UI tests**;
- the combined canonical result is **151 tests, zero failures**;
- no app-source, compiler, Clang, or Swift-concurrency warning was emitted.

Only the three external Xcode/iOS-runtime diagnostic families documented in the final
completion audit were emitted and accepted by exact classification. The verification
logs for this audit were preserved at the path reported by the release handoff; they are
temporary local evidence and are not part of the repository.

## Global conventions

**Files.** One primary type per file; file name equals type name. Extensions live with their own type until they outgrow it.

**Access control.** No `public` anywhere — there is one target ([ADR-13](03-Architecture.md#adr-13--one-target-folders-as-layers)). `private` where it protects something. Otherwise the default `internal`.

**Isolation.** Declared per type with a reason, never inherited by accident ([03-Architecture, section 5](03-Architecture.md#5-concurrency-contract)).

**Tests.** Swift Testing. Suite named after the type under test: `@Suite("ImageLoader")`. Test names are sentences stating the rule: `@Test("one of two observers cancelling does not stop the download")`. Doubles live in `PaginationAndAsyncImagesTests/TestSupport/`, never in the app target.

**Errors.** Typed throws wherever the error set is finite and known. `CancellationError` is never one of them ([02-API-Contract, section 8](02-API-Contract.md#8-apierror)).

## Repository infrastructure decisions

### CI simulator selection

`VERIFY_DEVICE` can override the simulator name used by the focused policy test and full
test run in `verify.sh`; when it is unset, the destination remains `iPhone Air`. The
GitHub Actions workflow sets it to `iPhone 16` only when the manually selected runner is
`macos-15`, whose default Xcode 16.4 image has no iPhone Air simulator. `macos-latest`
continues to use iPhone Air. The canonical local commands in `AGENTS.md` keep iPhone Air,
and the build destination remains generic.

### CI does not install an AI tool

The GitHub Actions workflow does not install Codex CLI or invoke a model-backed agent.
The `ProjectRuleTests` that call the local `codex execpolicy` checker skip when the CLI
is unavailable; the remaining policy, build, test, and warning checks still run. A
developer's local `verify.sh` exercises those execpolicy tests wherever Codex CLI is
installed.

### Localization stays English-only

The String Catalog keeps only `en`. A second language is not added now, because no
audience for it exists yet and an unrequested translation would be untested copy to
maintain in every later step. The catalog already holds every user-facing string, so
adding `uk` or another language means filling the catalog, not changing code. The
trigger and the payoff are tracked as row 15 of the technical debt registry.

---

## Step 0 — Project preparation

**Goal:** a clean project with the right build settings and the folder structure in place.

**Files:** build settings; `PaginationAndAsyncImages/` folder tree; delete `ContentView.swift`.

- [x] Delete `ContentView.swift`; leave `WindowGroup { Text("…") }` in the app entry point.
- [x] Build settings at **project** level, target overrides removed: `IPHONEOS_DEPLOYMENT_TARGET = 18.0`, `SWIFT_VERSION = 6.0`, `SWIFT_STRICT_CONCURRENCY = complete`.
- [x] `SWIFT_DEFAULT_ACTOR_ISOLATION = nonisolated` — see [ADR-10](03-Architecture.md#adr-10--default-actor-isolation-is-nonisolated). The template sets `MainActor`, which would silently defeat the whole exercise.
- [x] Create the folder tree from [03-Architecture, section 2](03-Architecture.md#2-layers-and-folder-structure); synchronized groups pick it up automatically.
- [x] Mirror the structure in `PaginationAndAsyncImagesTests/`, plus a `TestSupport/` folder.
- [x] `EXCLUDED_SOURCE_FILE_NAMES = .gitkeep` — synchronized groups otherwise copy empty-folder placeholders into the bundle as resources.
- [x] Create `Localizable.xcstrings`, even while empty.
- [x] `BuildConfigurationTests`: read `MinimumOSVersion` out of the built bundle and assert `18.0`. [ADR-01](03-Architecture.md#adr-01--minimum-ios-180) has no representation in code, so it regresses invisibly on Xcode updates.
- [x] Replace the template UI test with a launch smoke test — an empty UI target does not link, so a file is needed there now.

**Decision to confirm before doing it:** whether to adopt SwiftLint.
[ADR-03](03-Architecture.md#adr-03--no-asyncimage-no-third-party-libraries) bans third-party *libraries*; a developer tool that ships no code into the bundle is a different thing, and the [quality bar](#the-quality-bar) argues for it.
If adopted: config at the repo root, a build phase, and `force_unwrapping` / `force_try` / `force_cast` / `todo` as **errors**.
If not: those bans are enforced by review, and that goes in the debt registry.

**Decided: not adopted.** The final audit added an executable source-policy test for
the project-specific bans without adding a third-party build dependency — see [row 7
of the technical debt registry](#technical-debt-registry).

**Criterion:** the project builds and launches to an empty screen; zero warnings.

---

## Step 1 — Models, DTOs and decoding

**Goal:** the app's four types, and a decoding boundary pinned to a real payload.

**Files:** `Characters/Model/` — `Character.swift`, `Place.swift`, `Status.swift`, `Page.swift`. `Characters/Service/CharacterDTO.swift`, `CharacterPageDTO.swift`. `Tests/Fixtures/character-page-1.json`.

- [x] **Capture a real response** from `GET /character?page=1` and check it in as a fixture. Verify every claim in [02-API-Contract, section 2](02-API-Contract.md#2-response-envelope) against it and correct the document if it is wrong.
- [x] Also capture the `404` body for an out-of-range page.
- [x] `Character`, `Place`, `Status`, `Page<T>` — all `Sendable`, `Foundation` only.
- [x] `Status`: case-insensitive, `.unknown` fallback, does not throw. Docstring saying why, so nobody "fixes" it into a strict decoder.
- [x] DTOs, `private` to their file where the language allows.
- [x] Cursor parsing: `info.next` → `Int?`, as its own tested function. An unparseable link is a **decoding error**, not a `nil` cursor.
- [x] Mapping DTO → model in one place.
- [x] Tests: the decoding and mapping rows of [06-Testing, section 5](06-Testing.md#5-api-layer-test-cases).

**Discharges:** [BR-4](01-Specification.md#4-behaviour-rules) (the cursor).

**Criterion:** the fixture decodes into 20 `Character`s with `nextPage == 2`.

**Common mistake:** making `Place.url` a `URL`. The API returns `""` for an unknown origin, and a perfectly normal record then fails to decode — [02-API-Contract, section 4](02-API-Contract.md#4-dtos-and-models).

---

## Step 2 — Networking: `Endpoint`, `APIClient`, `APIError`

**Goal:** the URLSession layer, with the pipeline order that matters.

**Files:** `Networking/Endpoint.swift`, `APIClient.swift`, `APIError.swift`.
`Tests/TestSupport/StubURLProtocol.swift`.

- [x] `Endpoint`: path plus query items, URL built by `URLComponents`. No string concatenation, no interpolation into a path.
- [x] `APIError` with its three cases. `CancellationError` is **not** among them.
- [x] `APIClient.send`, in the order given in [02-API-Contract, section 9](02-API-Contract.md#9-request-pipeline).
- [x] `Task.checkCancellation()` between the download and the decode, with a docstring saying why it sits exactly there.
- [x] `nonisolated` and `Sendable`; decoding does not run on the main actor.
- [x] `StubURLProtocol` with all three capabilities from [06-Testing, section 2](06-Testing.md#2-the-two-seams): per-URL request counting, gated responses, and recording that `stopLoading()` was called.

**Criterion:** a `404` produces `.unacceptableStatus(404)`; the post-download,
pre-decode cancellation checkpoint produces `CancellationError` without entering the
decoder.

**Common mistake:** adding `case cancelled` to `APIError` because it makes a `catch` tidier. It makes every pull-to-refresh flash an error row.

---

## Step 3 — `CharacterService` and the `URLProtocol` stub

**Goal:** the seam the rest of the project is tested through.

**Files:** `Characters/Service/CharacterService.swift`, `RemoteCharacterService.swift`.

- [x] The one-method protocol, `Sendable`, preserving `CancellationError` alongside `APIError` ([ADR-16](03-Architecture.md#adr-16--character-service-preserves-cancellation)).
- [x] `RemoteCharacterService` composing `APIClient` and the mapping from step 1.
- [x] Register it on an ephemeral `URLSessionConfiguration`.
- [x] Tests: the rest of [06-Testing, section 5](06-Testing.md#5-api-layer-test-cases).

**Criterion:** every status, transport and cursor case in the section-5 table is green, with no network access.

**Note:** build the gating and the `stopLoading()` recording **now**, even though nothing needs them until step 10. Retrofitting them into a stub that other tests already depend on is the more expensive order.

---

## Step 4 — View model: page sequencing

**Goal:** the guard, and the reason no debounce is needed.

**Files:** `Characters/List/CharacterListState.swift`, `CharacterListViewModel.swift`. `TestSupport/FakeCharacterService.swift`.

- [x] `CharacterListState` as one enum ([03-Architecture, section 6](03-Architecture.md#6-presentation)).
- [x] The view model's state from [04-Pagination, section 1](04-Pagination.md#1-the-state). No `hasMore`, no `currentPage`.
- [x] `loadNextPageIfNeeded()` with the guard from [04-Pagination, section 3](04-Pagination.md#3-the-trigger-and-the-guard).
- [x] `nextPage` advances **only on success**.
- [x] `FakeCharacterService`: programmable per page, records requested pages in order.
- [x] Tests: the sequencing table in [06-Testing, section 4](06-Testing.md#4-pagination-test-cases).

**Discharges:** [BR-1, BR-2, BR-4](01-Specification.md#4-behaviour-rules).

**Criterion:** three trigger calls before a response produce exactly one request.

**Common mistake:** reaching for a debounce or a `Task.sleep` to stop duplicate triggers. The guard already does it, synchronously and exactly.

---

## Step 5 — Refresh and the generation counter

**Goal:** the one property that cancellation alone cannot provide.

- [x] `generation`, incremented by `refresh()`, compared at every completion.
- [x] `refresh()` per [04-Pagination, section 5](04-Pagination.md#5-refresh): cancel, bump, load page 1, `await` the task.
- [x] Refresh enters explicit `refreshing`, not a page-loading state — the list stays
  visible without showing the pagination footer.
- [x] Refresh does not clear `items`, does not reset `nextPage`, does not touch the image cache.
- [x] Tests: the refresh-race table in [06-Testing, section 4](06-Testing.md#4-pagination-test-cases).

**Discharges:** [BR-7, BR-8](01-Specification.md#4-behaviour-rules).

**Criterion:** a page-3 response released **before** the refreshed page 1 is still discarded.

**Common mistake:** trusting `cancel()`. Cancellation is cooperative; a request past its last checkpoint delivers anyway — [ADR-08](03-Architecture.md#adr-08--generation-counter-not-cancellation-alone).

---

## Step 6 — Failure states and retry

**Goal:** two error slots, manual retry, no auto-retry loop.

- [x] `.failedFirst` when `items` is empty, `.failedNext` otherwise ([BR-5](01-Specification.md#4-behaviour-rules)).
- [x] `retry()` as an exhaustive `switch` with no `default`.
- [x] Retry re-requests `nextPage` — the page that failed.
- [x] `catch is CancellationError` before `catch let error as APIError`.
- [x] Tests: the failure-and-retry table in [06-Testing, section 4](06-Testing.md#4-pagination-test-cases).

**Discharges:** [BR-2, BR-5, BR-6](01-Specification.md#4-behaviour-rules).

**Criterion:** after page 4 fails, a trigger does nothing and Retry requests page 4.

**Common mistake:** letting the trigger fire from `.failedNext`. On a network that is broken rather than absent, that is an unbounded request loop, and it only appears in exactly that condition.

---

## Step 7 — The list screen

**Goal:** the screen, with a real trigger and real error slots — placeholder images for now.

**Files:** `Characters/List/CharacterListView.swift`, `CharacterRow.swift`. `DesignSystem/ErrorStateView.swift`, `LoadingFooter.swift`.

- [x] `List` + `ForEach`, `switch` over `state` with no `default`.
- [x] Trigger on the last row's `onAppear`, distance as a named constant ([ADR-06](03-Architecture.md#adr-06--the-trigger-is-the-last-row)).
- [x] Full-screen `ErrorStateView` for `.failedFirst`; inline error row for `.failedNext`.
- [x] `LoadingFooter` for `.loadingNext`; nothing at all for `.endOfFeed`.
- [x] `.refreshable { await viewModel.refresh() }`.
- [x] `.task { viewModel.loadFirstPage() }`.
- [x] Rows sized for dynamic type — no fixed heights.
- [x] `CompositionRoot` assembling the real service.

**Discharges:** [BR-3, BR-5](01-Specification.md#4-behaviour-rules).

**Criterion:** the app scrolls a real endless feed against the real API. Airplane mode mid-scroll produces the inline error row; turning it off and tapping Retry continues the feed.

---

## Step 8 — `CacheKey` and `ImageMemoryCache`

**Goal:** the pure, easily-tested half of image loading.

**Files:** `Images/CacheKey.swift`, `ImageMemoryCache.swift`.

- [x] `CacheKey` with the six normalisation rules from [05-Image-Loading, section 2](05-Image-Loading.md#2-cachekey). A distinct `Hashable, Sendable` type, not a `String`.
- [x] `ImageMemoryCache`: `countLimit = 100`, `totalCostLimit = 100 MB`, cost = `bytesPerRow * height`.
- [x] Memory-warning subscription calling `removeAllObjects()`.
- [x] `Sendable`, **not** an actor — [05-Image-Loading, section 1](05-Image-Loading.md#1-the-pieces).
- [x] Tests: the parameterised key table and the cache table in [06-Testing, section 6](06-Testing.md#6-image-loading-test-cases).

**Discharges:** [BR-12](01-Specification.md#4-behaviour-rules).

**Criterion:** case differences in the host collide; case differences in the path do not.

**Common mistake:** lowercasing the whole URL. Paths are case-sensitive, and that collides two genuinely different images into one.

---

## Step 9 — `ImageLoader`: deduplication

**Goal:** N concurrent requests for one URL become one download. Reference counting comes next.

**Files:** `Images/ImageLoader.swift`, `ImageLoadError.swift`.

- [x] The actor, the in-flight table, `retain` joining an existing entry.
- [x] `complete` / `discard` removing the entry, with the identity check already in place.
- [x] Download and decode as a `nonisolated static` function — actor isolation is not held across the download.
- [x] `byPreparingForDisplay()`, off the main thread, with a docstring on why.
- [x] `Task.checkCancellation()` between download and decode.
- [x] `nonisolated func cachedImage(for:)` for the synchronous peek step 11 needs.
- [x] Tests: the deduplication rows of [06-Testing, section 6](06-Testing.md#6-image-loading-test-cases).

**Discharges:** [BR-10](01-Specification.md#4-behaviour-rules).

**Criterion:** ten concurrent calls for one URL produce one stub request and ten identical results.

**Common mistake:** making the shared task a child task. It then inherits the first caller's cancellation, and step 10 becomes impossible.

---

## Step 10 — `ImageLoader`: reference-counted cancellation

**Goal:** the hardest correctness property in the project ([ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation)).

- [x] `observers` on `Entry`; `retain` increments, `release` decrements.
- [x] `withTaskCancellationHandler` in `image(for:)`, with `onCancel` hopping back onto the actor to release.
- [x] Reaching zero: remove **and** cancel within one isolated step, with no `await` between them.
- [x] `Task.checkCancellation()` after the await, so a cancelled caller does not resolve with an image thirty seconds later.
- [x] The identity guard verified against the teardown race described in [05-Image-Loading, section 4](05-Image-Loading.md#4-reference-counted-cancellation).
- [x] Log line for "download finished with no observers" — an assertion in disguise; it should never fire.
- [x] Tests: every remaining row of [06-Testing, section 6](06-Testing.md#6-image-loading-test-cases).

**Discharges:** [BR-11](01-Specification.md#4-behaviour-rules).

**Criterion:** one of two observers cancelling leaves `stopLoading()` unrecorded and the survivor still gets the image; both cancelling records it exactly once.

**Common mistake:** an `await` between removing the entry and cancelling the task. A new observer slips into the gap, joins a task that is about to be cancelled, and waits forever.

**Write the tests first for this step.** Every rule here is about an interleaving, and an interleaving is not something the simulator will show you.

---

## Step 11 — `RemoteImage`

**Goal:** the SwiftUI side of cancellation.

**Files:** `Images/RemoteImage.swift`, environment key for the loader.

- [x] `.task(id: url)` — the whole cancellation story on this side.
- [x] The synchronous cache peek, and `animated: false` on that path.
- [x] Fade-in only for images that actually came off the network.
- [x] `catch is CancellationError` leaves the phase alone.
- [x] Placeholder is a fixed-size shape, not a `ProgressView`.
- [x] `@Entry` environment value; `ImageLoader` constructed in `CompositionRoot`.
- [x] Wire it into `CharacterRow`.

**Discharges:** [BR-13](01-Specification.md#4-behaviour-rules) — the row now shows a real remote image, and it is not an `AsyncImage`.

**Criterion:** scrolling fast up and down produces no flicker on cached rows, no broken-image icons, and no duplicate requests in the log.

**Common mistake:** treating `CancellationError` as a failure. The visible symptom is broken-image icons scattered across the list whenever the user scrolls quickly.

---

## Step 12 — The detail screen

**Goal:** the cheap screen, and the proof that the shared cache is doing its job.

**Files:** `Characters/Detail/CharacterDetailView.swift`.

- [x] `NavigationStack` + `navigationDestination`; the `Character` is passed in, not re-fetched.
- [x] Large image via `RemoteImage`, name, species, gender, status, origin, location.
- [x] Returning to the list preserves the scroll position.

**Criterion:** the detail image appears instantly — it is a cache hit from the row that was just tapped.

---

## Step 13 — Localisation, accessibility, logging

**Goal:** the standards from [03-Architecture, section 8](03-Architecture.md#8-engineering-quality-standards), applied rather than aspired to.

- [x] Every displayed string moved into `Localizable.xcstrings`. Zero displayed literals in code.
- [x] Error copy by `APIError` case; the offline case gets its own wording ([BR-9](01-Specification.md#4-behaviour-rules)).
- [x] Row accessibility label combining name, species and status into one phrase; avatars `.accessibilityHidden(true)`.
- [x] `accessibilityIdentifier` on rows for the UI test.
- [x] `os.Logger`, one subsystem, categories `networking` / `images` / `pagination`.
- [x] Full pass at the largest dynamic type setting and in dark mode.

**Discharges:** [BR-9](01-Specification.md#4-behaviour-rules).

**Criterion:** a grep for user-facing literals in `.swift` files returns nothing; VoiceOver reads a row as one sentence.

---

## Step 14 — UI smoke test

**Goal:** proof that the wiring is connected, end to end, with no network.

**Files:** `PaginationAndAsyncImagesUITests/CharacterListUITests.swift`.

- [x] Launch argument selecting the fake service; `CompositionRoot` honours it.
- [x] The scenario from [06-Testing, section 7](06-Testing.md#7-ui-tests).
- [x] No `sleep`, no screenshot comparison, no network.

**Criterion:** the suite passes in airplane mode.

---

## Technical debt registry

Kept in writing throughout.
The format is mandatory: **what was simplified — what breaks — when it becomes a problem — how it is paid off**.
Debt that is not written down is debt that has been forgotten.

| # | Simplified | What breaks | When it bites | How it is paid off | Status |
|---|---|---|---|---|---|
| 1 | One target instead of modules ([ADR-13](03-Architecture.md#adr-13--one-target-folders-as-layers), [ADR-32](03-Architecture.md#adr-32--one-target-is-retained-with-executable-boundary-guards)) | Target-wide `internal` visibility still cannot prevent every cross-folder dependency at compile time | A third feature, multi-team ownership, independent reuse, or a policy-test failure that access control should prevent | Split into SPM targets along the existing folder boundaries | open, accepted for the completed scope |
| 2 | Folder boundaries originally had no executable guard | A DTO or service dependency could enter presentation without review noticing | The final completion audit | Added repository-policy tests for model imports, DTO confinement, shared-layer feature independence, and view/service boundaries | resolved in final audit |
| 3 | Memory-only image cache ([ADR-09](03-Architecture.md#adr-09--memory-only-image-cache-with-explicit-bounds)) | Nothing survives a cold launch; every relaunch re-downloads every avatar | Any real use on a metered connection | A disk layer behind the same `ImageMemoryCache` interface | open, explicitly out of scope for the current version |
| 4 | Reference-counted cancellation discards near-complete downloads ([ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation)) | Fast scrolling on a slow connection starts and abandons the same image repeatedly | Immediately, on a slow connection — this is a deliberate cost, not a latent one | Delete `entry.task.cancel()` in `release`; the rest of the design stays | accepted deliberately, for the exercise |
| 5 | Trigger on the last row ([ADR-06](03-Architecture.md#adr-06--the-trigger-is-the-last-row)) | The list visibly stalls at the bottom on a slow connection | Immediately, again by choice | Raise the view model's `prefetchDistance` default; an injected non-zero distance has a trigger-window test | accepted deliberately, for the exercise |
| 6 | CI was absent | Every Definition-of-Done check depends on someone remembering to run it | The first skipped local run | Added the offline GitHub Actions workflow, including the Codex policy tests, verification, runner choice, and uploaded logs | resolved by the CI workflow |
| 7 | No SwiftLint | General style is not linted beyond the compiler and tests | The project adopts organization-wide style rules beyond its documented standards | Add the team's chosen formatter/linter configuration | open, accepted; project-specific banned constructs are now enforced by `RepositoryPolicyTests` |
| 8 | One blank page in the launch-argument character service before Step 14 | The UI smoke test could prove only an offline launch, not pagination or accessible row content | Step 14 | Replaced it with a deterministic two-page fixture and assertions | resolved in Step 14 |
| 9 | Views render `Character` directly instead of a dedicated view state | Display formatting can be duplicated across views and presentation logic can accumulate in the view layer | When multiple screens need the same display fields, or a screen needs non-trivial derived presentation state | Add presentation-specific view-state types that map `Character` into display-ready values at the presentation boundary | resolved in Step 16 |
| 10 | Characters cannot be marked as favorites | Users cannot retain or revisit a chosen character, and the app has no state/action boundary for a favorite control | When a user-facing favorite action is added to the detail or list screen | Add a favorite store and presentation state containing `isFavorite`; expose toggle as an action outside the value-like view state | resolved in Step 23 |
| 11 | `APIError` in `Networking` maps itself to localized user-facing copy | The network boundary knows presentation concerns, so changing error copy requires editing a lower layer and the boundary cannot be reused independently of the UI | When the Favorites feature introduces a presentation mapping layer | Add a `ViewStateFactory` in the presentation layer; move `APIError` → error-copy mapping there alongside `Character` → view-state mapping and favorite state | resolved in Step 23 |
| 12 | The remaining automated coverage for the Step 20–23 extension was deferred until Step 23 | Favorites behavior could regress without dedicated store, view-model, symbol, accessibility, navigation, and relaunch coverage | Before release, CI adoption, or the next change to favorites | Added the complete favorites table from `06-Testing.md` and required the canonical full suite | resolved in Step 23 |
| 13 | No `main` branch ruleset | Direct pushes can bypass pull requests and the required `Gate` check; review and signed-commit requirements are not enforced | Before accepting outside contributions or relying on CI as a merge gate | Create an active `main` ruleset for the default branch with no bypass list; require pull requests with zero approvals, stale-approval dismissal, linear history, signed commits, and the up-to-date `Gate` check | deferred, open |
| 14 | Commit and tag signing is not configured | Commit provenance cannot be cryptographically verified and the signed-commit rule cannot be enabled | Before enforcing signed commits, publishing signed tags, or presenting the repository as a regulated-project example | Configure SSH signing, add the public key as a GitHub Signing Key, sign the pending and future commits and tags, then require signatures in the `main` ruleset | deferred, open |
| 15 | The String Catalog has only `en` | Users who need another language, such as Ukrainian, get English copy | The first audience or customer that needs a language other than English | Add the language to `Localizable.xcstrings`, translate every key, and extend the localization checks in `06-Testing.md` to it | deferred, open |

New rows are added at the moment a simplification is accepted, not at the moment it starts hurting.
Rows 13 and 14 record the GitHub governance and signing work deferred on 2026-12-20.
Row 15 records the localization decision of 2026-12-20.

---

## v2 — Confirmed extension plan

The v1 plan is complete. Steps 15–23 extend the app with a two-tab root, a second
paginated resource, two character layouts, server-side status filtering, and debounced
server-side name search.
Every step remains subject to the Definition of Done above.

### Scope decisions

- The root uses two tabs: **Characters** and **Episodes**. Each tab retains its own
  navigation and loaded state while the user switches tabs.
- Step 16 introduced a list layout and a grid layout with exactly two characters per
  row. Switching layouts does not reload or discard characters; Step 24 makes the grid
  column count adaptive.
- Characters support server-side status filtering — All, Alive, Dead, and Unknown —
  plus server-side name search. Both parameters compose, so every page belongs to the
  selected status/name query.
- Step 21 preserves the selected character layout across app launches. Only this
  presentation preference and Step 23's favorite identifiers persist; the loaded feed,
  selected status filter, name search text, and navigation path remain process-local.
- Episodes come from `GET /episode`. The current Episodes tab is a paginated list;
  episode filtering and an episode detail screen are out of scope.
- The second paginated resource is the proof point for the existing pagination
  design. Do not introduce a generic paginator before the character and episode
  implementations have been compared.

---

## Step 15 — Tab root and independent tab state

**Goal:** turn the single-screen app into a two-tab shell without disrupting the
completed Characters experience.

- [x] Replace the app root with a tab bar containing Characters and Episodes.
- [x] Preserve the Characters tab's navigation stack and loaded pages while another
  tab is active; later layout and status choices will belong to that same tab state.
- [x] Establish the Episodes tab's composition boundary without starting its network
  implementation yet.
- [x] Add accessibility labels and identifiers for the tabs, plus offline UI coverage
  for switching tabs.

**Criterion:** switching away from Characters and back never starts a duplicate
character request or resets its visible state.

---

## Step 16 — Character list and two-column grid layouts

**Goal:** allow a user to choose how the existing character feed is displayed.

- [x] Add a list/grid layout choice with accessible, localised controls.
- [x] Keep the existing character row in list mode and add a grid card sized for two
  characters per row.
- [x] Use the same image-loading pipeline in both layouts.
- [x] Keep pagination, refresh, retry, empty/error states, and detail navigation
  correct in either layout.
- [x] Add unit and UI coverage proving layout changes preserve loaded items and do
  not create duplicate requests.

**Criterion:** switching layout changes presentation only; the current data set,
scroll position where SwiftUI permits it, and next-page cursor stay intact.

---

## Step 17 — Status-only character filtering

**Goal:** filter the complete character result set by status, not merely the pages
already loaded on screen.

- [x] Introduce the four filter choices: All, Alive, Dead, and Unknown.
- [x] Send the selected status as the API's `status` query parameter; All omits it.
- [x] A filter change cancels the active load, advances the generation, resets paging,
  and requests page 1 for the new selection.
- [x] Present an intentional no-results state separately from a recoverable error.
- [x] Preserve the selected list/grid layout while filtering.
- [x] Add tests for query construction, page reset, cancellation/stale-result races,
  no results, retry, and offline UI selection.

**Criterion:** no response belonging to the previous status can overwrite the newly
selected status's result set.

---

## Step 18 — Episodes API boundary

**Goal:** add a fully tested remote boundary for the Episodes tab.

- [x] Capture success, no-match, malformed, and failure fixtures for `/episode`.
- [x] Add the episode model, DTOs, cursor mapping, endpoint request, and service seam.
- [x] Map the required list fields: identifier, name, episode code, and air date.
- [x] Keep the character URL array at the service boundary until a later feature needs
  it; the initial episode list does not fetch episode characters.
- [x] Test decoding, mapping, HTTP/transport failures, cancellation, and pagination
  with no real network access.

**Criterion:** episode pages decode and paginate entirely through fake services and
the existing `URLProtocol` test seam.

---

## Step 19 — Episodes tab and paginated list

**Goal:** deliver the second tab's list experience with the same correctness rules as
Characters.

**Files:** `Episodes/List/` — `EpisodeListView.swift`, `EpisodeListViewModel.swift`,
`EpisodeListState.swift`, `EpisodeListItemViewState.swift`, and `EpisodeRow.swift`.

**Implementation comparison:** Episodes uses private `LoadKind` and `Phase` enums and
derives its public presentation state, while Characters keeps its direct state-machine
implementation. Do not extract a generic paginator until the Step 20 review compares
both tested approaches ([ADR-26](03-Architecture.md#adr-26--episodes-separates-load-intent-from-presentation-state)).

- [x] Add an Episodes view model and its explicit loading, next-page, failure, retry,
  refresh, and end-of-feed states.
- [x] Add episode rows showing episode code, title, and air date.
- [x] Implement last-item pagination, pull-to-refresh, full-screen first-page errors,
  and inline later-page errors.
- [x] Keep the Episodes tab list-only; do not add episode search, filters, or detail
  navigation in this version.
- [x] Test request sequencing and all pagination races independently of Characters.

**Criterion:** all episode pages can be loaded, refreshed, and retried offline without
changing the Characters tab's state.

---

## Step 20 — Cross-feature integration and UI regression coverage

**Goal:** prove the expanded app works as one offline, accessible experience.

- [x] Extend the launch-argument fixture services to cover Characters layouts,
  status-filtered character pages, and paginated Episodes pages.
- [x] Rename the shared launch argument so it no longer describes only the Character
  fixture service.
- [x] Add UI tests for list/grid switching, status filtering, tab switching, and
  episode pagination.
- [x] Verify accessibility labels, identifiers, Dynamic Type, and dark mode for both
  tabs and both character layouts.
- [x] Reassess the two pagination implementations and record whether a generic
  abstraction would remove duplication without obscuring their behaviour
  ([ADR-30](03-Architecture.md#adr-30--pagination-orchestration-remains-feature-specific)).

**Criterion:** the full suite passes without real API access, and a tab switch cannot
cross-contaminate the two resources' state.

---

## Step 21 — Persist the character layout preference

**Goal:** restore the user's chosen list or grid layout when the app launches again,
without introducing persistence for feed data or other transient state.

**Decision confirmed:** `UserDefaults` behind an injected preference-store protocol;
see [ADR-27](03-Architecture.md#adr-27--layout-restoration-uses-an-injected-userdefaults-store).

- [x] Restore the last selected layout before the Characters screen is first rendered;
  use list layout when no preference exists.
- [x] Persist a layout change without reloading, resetting, or otherwise changing the
  character feed.
- [x] Keep the loaded items, pagination cursor, status filter, failures, refresh state,
  and navigation path process-local.
- [x] Add deterministic tests using an isolated preference store, including first launch,
  restoration, replacement of a saved value, and no cross-test leakage.
- [x] Add offline UI coverage that relaunches the app and verifies the restored layout.

**Criterion:** after choosing Grid, terminating, and relaunching, the Characters tab
opens in Grid; a fresh installation opens in List.

---

## Step 22 — Debounced server-side character name search

**Goal:** search the complete character result set by name without allowing a prior
query or status response to overwrite the current feed.

**Decision confirmed:** a two-second, view-model-owned debounce; see
[ADR-28](03-Architecture.md#adr-28--character-name-search-debounces-in-the-view-model).

- [x] Add a localized search field backed by process-local search text.
- [x] Send a non-empty name as the API's `name` query parameter alongside the selected
  status filter; blank input omits `name`.
- [x] Debounce edits for two seconds, then cancel the active request, advance the
  generation, reset pagination, and request page 1.
- [x] Make status changes and refresh cancel a pending debounce and immediately use
  the current name query.
- [x] Preserve the selected layout and map a first-page 404 for a non-empty name to
  the intentional no-results state.
- [x] Add deterministic unit and offline UI coverage for the debounce, query
  composition, reset, no-results, and stale-result behavior.

**Criterion:** after typing a name and waiting two seconds, the Characters tab shows
only that server-side result set; clearing the query restores the current
status-filtered feed without a stale response replacing it.

---

## Step 23 — Local character favorites

**Goal:** let users mark characters as local favorites without adding a remote API
state or leaking mutable selection into list item value states.

**Decisions confirmed:** favorites persist across full app relaunches; the favorite
control appears in character list, grid, and detail. See
[ADR-29](03-Architecture.md#adr-29--favorite-identifiers-persist-through-an-injected-local-store).

**Read before implementation:** [01-Specification](01-Specification.md),
[03-Architecture](03-Architecture.md), and [06-Testing](06-Testing.md).

- [x] Add an injected `CharacterFavoriteStore` backed by `UserDefaults`; persist only
  character IDs and restore them before the Character screen renders.
- [x] Keep favorite IDs and the `toggleFavorite` action in `CharacterListViewModel`;
  derive `CharacterListItemViewState.isFavorite` from those IDs without storing a
  second mutable item-state array.
- [x] Add the accessible local favorite control to list, grid, and detail. Its symbol
  switches between `star` and `star.fill`, and activating it does not navigate from a
  list or grid item.
- [x] Add presentation factories: move `Character` → list-item mapping out of the view
  model and `APIError` → localized error copy out of `Networking`.
- [x] Preserve pagination, filter, search, layout, and navigation behavior. Favorite
  toggles must make no remote call and must not store full `Character` values.
- [x] Add the unit and UI coverage listed in [06-Testing](06-Testing.md#character-favorites).

**Criterion:** toggling a character in one presentation immediately updates every
visible favorite control; after relaunching, the same characters remain favorites while
the feed itself remains process-local.

**Test policy:** automated tests are required. The complete Step 20–23 unit and offline
UI coverage is green, and technical-debt row 12 is resolved in this step.

---

## Explicitly out-of-scope follow-on directions

### Other optional directions

| Direction | What it tests | Expected size |
|---|---|---|
| Disk cache for images | whether the cache is really behind an interface | one new type, one line in `CompositionRoot` |
| Episode filtering | whether the Episodes boundary generalises query handling | a query model and endpoint parameters |
| A second language | the quality of the localisation setup | filling in the catalogue, zero `.swift` edits |

The final row is the fastest check available: if adding a language requires touching a
Swift file, the localisation was not complete.

---

## Rough size

| Steps | Topic | Time |
|---|---|---|
| 0 | Setup | ~1 h |
| 1–3 | Models and the API layer | ~5 h |
| 4–6 | Pagination in the view model | ~5 h |
| 7 | The list screen | ~3 h |
| 8–11 | Image loading | ~8 h |
| 12–14 | Detail, polish, UI test | ~5 h |

Roughly 27 hours.
Steps 9 and 10 are the ones that will take longer than they look, and they are the reason the project exists.

---

## v3 — Adaptive Character grid

### Scope decision

The persisted Character layout remains List or Grid. When Grid is selected, its column
count is derived from available content width: fit as many cards as possible while
keeping each card at or above a minimum readable width. The count is not persisted.
Rotation, iPad sizing, and window resizing change presentation only and preserve the
loaded feed and all Character feature state. See [ADR-34](03-Architecture.md#adr-34--grid-columns-adapt-to-available-content-width).

## Step 24 — Adaptive Character grid columns

**Goal:** make the Character Grid use available screen space effectively across phone
orientations, iPad sizes, and window resizing.

**Read before implementation:** [01-Specification](01-Specification.md),
[03-Architecture](03-Architecture.md), and [06-Testing](06-Testing.md).

- [ ] Replace the fixed two-column grid with a width-adaptive column policy that fits
  as many cards as possible while respecting a named minimum readable card width.
- [ ] Validate and document the minimum card width against card content and supported
  Dynamic Type sizes; keep the resulting column count derived and transient.
- [ ] Preserve the saved List/Grid choice. Do not persist the column count or change
  list/grid preference behavior.
- [ ] Recompute columns when available content width changes, including rotation,
  iPad layouts, and supported window resizing.
- [ ] Preserve loaded items, pagination, filter, search, favorites, failures, refresh,
  and navigation when the column count changes.
- [ ] Add deterministic column-policy tests at narrow, wide, and boundary widths, plus
  offline UI coverage for compact and wide layouts and state preservation.

**Criterion:** changing the available content width while Grid is selected changes the
number of columns to fit the space without narrowing cards below the documented minimum
or changing the saved layout mode or Character feature state.
