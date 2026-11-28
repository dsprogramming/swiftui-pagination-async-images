# Project documentation

A learning iOS app showing endless lists of characters and episodes from the Rick and Morty API.
The point is technique, not a product: pagination, asynchronous image loading without `AsyncImage`, and an API layer over `URLSession`.

| Document | Contents |
|---|---|
| [01 — Specification](01-Specification.md) | goal, **quality bar**, terminology, screens, behaviour rules BR-1…BR-19, error presentation, scope boundaries, done criteria |
| [02 — API contract](02-API-Contract.md) | endpoints, the response envelope, the cursor, DTO ↔ model mapping, `Status` decoding, `APIError`, the request pipeline |
| [03 — Architecture](03-Architecture.md) | layers and folders, dependency rules, DI, the concurrency contract, engineering standards, 34 ADRs |
| [04 — Pagination](04-Pagination.md) | the state machine, the trigger and the guard, refresh and the generation counter, retry, a table of 12 race scenarios |
| [05 — Image loading](05-Image-Loading.md) | `CacheKey`, the memory cache, reference-counted cancellation, download and decode, `RemoteImage` |
| [06 — Testing](06-Testing.md) | the pyramid, the two seams, the network policy, test-case tables, behaviour-rule coverage map |
| [07 — Development plan](07-Development-Plan.md) | completed Steps 0–23, planned Step 24, final audit evidence, Definition of Done, technical debt registry |
| [08 — Codex CLI infrastructure](08-Codex-CLI-Infrastructure.md) | user/project configuration, trust, rules, read-only reviewers, hooks, skills, CLI operations, verification, security, and rollback |
| [09 — AI development system](09-AI-Development-System.md) | concise overview of the Codex model boundary, instructions, trust, rules, hooks, project skills, specialist agents, and verification system |
| [spec.md](spec.md) | the original input the skeleton was generated from — historical, not maintained |

Start from the [development plan](07-Development-Plan.md); it records the completed
implementation and the accepted boundaries for any future maintenance or version.

## Working language

**English only** — documentation, code, comments, commit messages, test names, and replies.
See [AGENTS.md](../AGENTS.md#working-language).

## Quality bar

**Code is written at the level of a Senior iOS Engineer in production on a large product with a large team.**

The feature scope is deliberately small — two tabs, two list endpoints, one Character
detail screen, no auth, and only local layout and favorite-ID preferences rather than
persisted feed data.
The engineering quality is not.
These are different axes, and cutting the first is never permission to cut the second.

Statement and consequences: [Specification, section 1.1](01-Specification.md#11-code-quality-bar--the-base-requirement).
Concrete standards: [Architecture, section 8](03-Architecture.md#8-engineering-quality-standards).

## Why this document set

This project does not need a separate domain-model chapter.
The remote-facing model is `Character`, `Place`, `Status`, `CharacterStatusFilter`,
`Episode`, and `Page<T>` — six value types with no invariants, consistency boundaries,
or domain behaviour.
A domain-model document would be padding.

So the substance moved to where it actually lives.
`02-API-Contract` replaces the domain chapter, because the interesting decisions are all at the boundary with the remote service.
Pagination and image loading each get a document of their own rather than a section inside Architecture, because they *are* the project: each carries concurrency semantics that need a table of cases, each maps onto a test suite, and each is what gets re-read while writing code.
Architecture is then free to stay about structure, and those two stay about behaviour under concurrency.

The documentation instead keeps its detail where it is useful: ADRs, a Definition of
Done, the checked step plan, behavior tables, and the technical-debt registry.

## Key decisions in one paragraph

One target, folders as layers, no dependencies, no `AsyncImage`.
The list view model is `@MainActor @Observable` with its state as a single enum rather than a handful of booleans, so impossible states cannot be spelled.
`nextPage` advances only on success, which makes ordinary first/next-page Retry repeat
the failed page without extra state; the two documented refresh-retry policies remain
feature-specific.
Refresh cancels, then increments a generation counter — because cancellation is cooperative and a cancelled request still delivers, which cancelling alone can never fix.
Pagination tasks belong to the tab-retained view models, so tab switches do not cancel
them and SwiftUI task reappearance cannot start page 1 twice.
`ImageLoader` is an actor holding an in-flight table keyed by a normalised URL, so two rows showing the same avatar produce one download; it reference-counts observers and cancels the download when the last one leaves.
Default actor isolation is `nonisolated` at project level, because the Xcode template's `MainActor` default would quietly pull JSON decoding and image decoding onto the main actor and silently defeat the whole exercise.
Tests never touch the real network: a fake service above, a stubbed `URLProtocol` below.

## Changes vs. spec.md

`docs/spec.md` is the thin specification the skeleton was generated from.
Two of its decisions were deliberately reversed, and one of its justifications does not survive contact with the API.

| spec.md said | Decided instead | Why |
|---|---|---|
| Next page requested at the **fifth-from-last** row | at the **last** row | The mechanism being practised is the guard, not the prefetch distance. Cost: the footer spinner is visible at every page boundary. Bounded by a named constant — [ADR-06](03-Architecture.md#adr-06--the-trigger-is-the-last-row) |
| Cell-level cancellation **does not** cancel the shared download; the bytes still land in the cache | **Reference-counted**: the download is cancelled when its last observer leaves | The spec's version is one idea; this is that idea plus `withTaskCancellationHandler` plus a teardown race worth getting right. Cost: fast scrolling discards near-complete downloads — [ADR-07](03-Architecture.md#adr-07--reference-counted-image-cancellation) |
| DTOs are separate "so the API's `snake_case` never leaks" | DTOs are separate, for other reasons | This API has no `snake_case` fields. The split earns its place on `String` → `URL`, `String` → `Status`, and four unused fields dropped — [ADR-04](03-Architecture.md#adr-04--dtos-separate-from-models) |
| Tests are v2 | Tests are part of every step | A step with no green tests is not a finished step — [Definition of Done](07-Development-Plan.md#definition-of-done) |
| Errors described loosely as "error row with Retry" | Two error slots, specified | First-page failure is full-screen; later failures are inline and keep loaded pages. Retry is manual and re-requests the page that failed — [BR-5, BR-6](01-Specification.md#4-behaviour-rules) |

Both reversals cost real product quality and buy learning value.
That trade is correct here and would not be in a shipping app, so both rows carry an explicit "how it is undone" line in the [technical debt registry](07-Development-Plan.md#technical-debt-registry).
