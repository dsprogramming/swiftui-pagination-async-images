<div align="center">

# Pagination & Async Images

### An educational SwiftUI and Codex CLI engineering demo

![Version](https://img.shields.io/badge/version-0.1-5B5BD6)
![iOS](https://img.shields.io/badge/iOS-18.0%2B-111111)
![Swift](https://img.shields.io/badge/Swift-6.0-F05138)
![Xcode](https://img.shields.io/badge/Xcode-26.5-147EFB)
![Codex CLI](https://img.shields.io/badge/Codex_CLI-0.147.0-412991)
![License](https://img.shields.io/badge/license-MIT-2EA44F)
[![CI](https://github.com/dsprogramming/swiftui-pagination-async-images/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/dsprogramming/swiftui-pagination-async-images/actions/workflows/ci.yml)

**AI development infrastructure · deterministic testing · SwiftUI architecture**

</div>

> [!IMPORTANT]
> **This is a demo exclusively for educational purposes.** It demonstrates AI-assisted development infrastructure, software testing, and SwiftUI engineering techniques. It is not a production application and is not intended for production use.

This repository is an educational engineering sample built with SwiftUI and developed with Codex CLI.
Its main purpose is to make the development system visible: project instructions, safety rules, hooks, reusable skills, read-only review agents, and an offline verification workflow are versioned alongside the app and tests.
The app provides a concrete setting for practicing pagination, Swift concurrency, cancellation, and a custom asynchronous image pipeline.

## Contents

- [Getting started](#getting-started)
- [AI-assisted development system](#ai-assisted-development-system)
- [Testing strategy and results](#testing-strategy-and-results)
- [Architecture and engineering practices](#architecture-and-engineering-practices)
- [Technology stack and versions](#technology-stack-and-versions)
- [The app](#the-app)
- [Documentation map](#documentation-map)
- [Known gaps](#known-gaps)
- [Project status](#project-status)
- [Author](#author)
- [License and attribution](#license-and-attribution)

## Getting started

### Requirements

- macOS with Xcode 26.5 or a compatible version that supports Swift 6 and the iOS 18 SDK;
- an iPhone Air simulator for the repository's canonical test command (`VERIFY_DEVICE` overrides the simulator name; CI uses `iPhone 16` on `macos-15`);
- Codex CLI 0.147.0 for the documented Codex workflows (other versions may behave differently);
- no third-party package installation.

Clone the repository and open the project:

```bash
git clone https://github.com/dsprogramming/swiftui-pagination-async-images.git
cd swiftui-pagination-async-images
open PaginationAndAsyncImages.xcodeproj
```

Build from the terminal:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj \
    -scheme PaginationAndAsyncImages \
    -destination 'generic/platform=iOS Simulator' \
    build
```

Run the canonical simulator test suite:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj \
    -scheme PaginationAndAsyncImages \
    -destination 'platform=iOS Simulator,name=iPhone Air' \
    test
```

For the full repository verification, including Codex infrastructure checks and the fixture-policy gate, use [`$verify-project`](.agents/skills/verify-project/SKILL.md).

## AI-assisted development system

AI is used as a development tool through Codex CLI; the iOS app does not contain an AI feature or an OpenAI API integration.
The repository demonstrates how to give an AI coding agent a clear working contract, constrain risky operations, package repeatable workflows, and check its output with independent automated gates.

### Repository-owned Codex tooling

| Capability | Where it lives | What it demonstrates |
|---|---|---|
| Project instructions | [`AGENTS.md`](AGENTS.md) | A durable contract for scope, documentation, test isolation, language, quality, and Git handoff |
| Project configuration | [`.codex/config.toml`](.codex/config.toml) | Enables hooks and bounded subagent support without selecting a model, credentials, sandbox, or approval policy |
| Command rules | [`.codex/rules/project.rules`](.codex/rules/project.rules) | Classifies command families as allowed, requiring a prompt, or forbidden |
| Lifecycle hooks | [`.codex/hooks.json`](.codex/hooks.json) and [`.codex/hooks/`](.codex/hooks/) | Checks commands before execution and reports whitespace issues after edits |
| Specialist reviewers | [`.codex/agents/`](.codex/agents/) | Provides read-only reviews for Swift concurrency, test isolation, and documentation accuracy |
| Project skills | [`.agents/skills/`](.agents/skills/) | Packages the one-step implementation workflow, change review, and full verification workflow |
| Infrastructure checks | [`.codex/tests/`](.codex/tests/) | Exercises hook decisions, command rules, verification behavior, and skill structure |
| Full verification | [`verify.sh`](.agents/skills/verify-project/scripts/verify.sh) | Runs policy checks, an offline-fixture gate, the canonical build and tests, and warning classification |
| Continuous integration | [`.github/workflows/ci.yml`](.github/workflows/ci.yml) | Runs the Codex policy tests and offline verification on pushes to `main`, pull requests, and manual dispatch |

The project keeps user-specific configuration out of Git.
It does not choose the developer's Codex model or profile, store credentials, or add repository MCP servers, plugins, automations, or hosted integrations.
Trust and the limits of the hooks and rules are explained in the [Codex CLI infrastructure guide](docs/08-Codex-CLI-Infrastructure.md).

### Typical Codex workflows

Start Codex from the repository root after reviewing `AGENTS.md`, `.codex/`, and `.agents/skills/`:

```bash
codex
```

The repository skills make common workflows repeatable:

```text
Use $next-step to implement the next development-plan step.
Use $review-change to review main..HEAD.
Use $verify-project before the Git handoff.
```

The verification workflow can also be invoked without an interactive session:

```bash
codex exec 'Use $verify-project to run the complete offline verification workflow.'
```

Codex CLI shell completion and user-level configuration are per-developer setup.
They are not changed by cloning this repository.

## Testing strategy and results

Testing is a core part of the sample.
The suite is designed around deterministic seams and observable behavior, especially asynchronous state changes and cancellation races that are difficult to reproduce reliably by tapping through an app.

### Test layers

| Layer | Tool | What it covers |
|---|---|---|
| Unit and policy tests | Swift Testing | Pure transformations, API decoding, view-model state machines, image loading, persistence, configuration, and repository rules |
| UI integration tests | XCTest / XCUITest | Offline user flows using the real views and view models with injected fixture services |
| Codex infrastructure tests | Python `unittest` | Hook behavior, command-rule policy, warning classification, and skill structure |
| Build and complete suite | `xcodebuild` via `$verify-project` | Canonical simulator build, test run, fixture gate, and warning classification |

### Deterministic and offline by design

- Tests never call the live character-and-episode API.
- Fake services drive view-model tests; a stubbed `URLProtocol` keeps the real request and response handling testable without real transport.
- Suspended requests are released explicitly to test races, cancellation, request deduplication, stale-response rejection, retry behavior, and pagination ordering.
- Search debounce timing is controlled through an injected sleeper instead of waiting on wall-clock delays.
- UI tests launch the real application against fixture services and assert stable accessibility identifiers and labels; they do not rely on screenshots or the network.
- A focused fixture-policy gate must pass before the complete suite can run.

### Documented release audit

The latest recorded public-release verification passed **151 offline tests**: 139 Swift unit and policy tests plus 12 UI tests, with zero test failures.
The audit also recorded a successful canonical build with warnings treated as errors and no app-source, compiler, Clang, or Swift-concurrency warnings.
Xcode and simulator runtime diagnostics outside the project are documented in the development plan and warning classifier.

The written [testing strategy](docs/06-Testing.md) includes test-case tables, test seams, offline rules, known limitations, and a mapping from each specified behavior rule to automated coverage.
This sample has a documented test plan; it does not currently use a standalone Xcode `.xctestplan` file.

Run the full offline verification workflow with:

```bash
./.agents/skills/verify-project/scripts/verify.sh
```

## Architecture and engineering practices

The application is intentionally small in feature scope so the implementation can focus on state, concurrency, and boundaries.
The architectural decisions and their rationale are recorded in the [architecture guide](docs/03-Architecture.md), with behavior-specific contracts in the [pagination](docs/04-Pagination.md) and [image-loading](docs/05-Image-Loading.md) guides.

| Area | Implementation |
|---|---|
| UI and state | SwiftUI views with `@Observable` view models and explicit feature state |
| Pagination | Independent Character and Episode feeds with retained per-tab state, guarded triggers, retry, refresh, and stale-response rejection |
| Networking | A small `URLSession` API client, typed errors, DTO-to-model mapping, and explicit cursor parsing |
| Image loading | A custom actor-based loader with normalized cache keys, bounded memory caching, request deduplication, and reference-counted cancellation |
| Concurrency | Swift 6 strict concurrency, explicit isolation, cancellation checkpoints, and owned task lifetimes |
| Persistence | Local Character layout preference and favorite identifiers; remote feed state remains process-local |
| Quality boundaries | String Catalog localization, accessibility identifiers and labels, warnings as errors, and executable repository-policy checks |

The sample deliberately excludes disk caching, persisted remote feeds, Episode detail and filtering, third-party networking or image libraries, and a generic paginator.
These are documented scope boundaries, not unfinished production features.

## Technology stack and versions

| Technology | Version or role |
|---|---|
| Swift | 6.0 language mode with complete strict-concurrency checking |
| SwiftUI | Apple UI framework; used for the iOS application interface |
| iOS | 18.0 minimum deployment target |
| Xcode | 26.5 project and documented release-audit toolchain |
| Codex CLI | 0.147.0, as described by the maintained Codex infrastructure guide |
| Swift Testing | Unit and repository-policy test framework included with the Xcode toolchain |
| XCTest / XCUITest | Offline UI automation included with the Xcode toolchain |
| Python `unittest` | Codex infrastructure policy tests; Python version is not pinned by this repository |
| Networking | Foundation `URLSession`; no third-party networking package |
| Image caching | Foundation `NSCache` with a project-owned loader; no third-party image package |
| API data source | Public Rick and Morty character and episode API, used by the app; tests use local fixtures |

The project does not pin a Codex model, Python runtime, or third-party package versions.
The Codex CLI version is developer-managed; the version above records the infrastructure guide's documented behavior baseline.

## The app

The app provides two paginated feeds as a practical setting for the engineering work:

| Feature | Demonstration |
|---|---|
| Characters | Paginated list and adaptive grid, detail navigation, status filtering, debounced name search, and local favorites |
| Episodes | Independent paginated tab whose loaded state is retained when switching tabs |
| Images | Asynchronous image loading with a bounded memory cache, shared-request deduplication, cancellation, and retry presentation |
| Persistence | Favorite identifiers and list/grid preference only |

## Documentation map

The maintained documentation lives in [`docs/`](docs/README.md):

| Document | What it explains |
|---|---|
| [Documentation index](docs/README.md) | Project quality bar, key decisions, and links to the maintained contracts |
| [Specification](docs/01-Specification.md) | Scope, screen behavior, requirements, and quality criteria |
| [API contract](docs/02-API-Contract.md) | Endpoints, DTO mapping, cursors, errors, and service boundaries |
| [Architecture](docs/03-Architecture.md) | Layers, concurrency, engineering standards, and architecture decision records |
| [Pagination](docs/04-Pagination.md) | Feed state machines, triggers, retry, refresh, and race scenarios |
| [Image loading](docs/05-Image-Loading.md) | Cache behavior, request deduplication, cancellation, and `RemoteImage` |
| [Testing strategy](docs/06-Testing.md) | Deterministic seams, offline policy, test cases, and behavior coverage map |
| [Development plan](docs/07-Development-Plan.md) | Completed work, verification evidence, Definition of Done, and technical debt |
| [Codex CLI infrastructure](docs/08-Codex-CLI-Infrastructure.md) | Configuration, trust, rules, hooks, agents, skills, security, and verification |
| [AI development system](docs/09-AI-Development-System.md) | Concise overview of repository-owned AI development infrastructure |

[`AGENTS.md`](AGENTS.md) defines the repository's working contract.
[`docs/spec.md`](docs/spec.md) is historical input for the original skeleton and is superseded by the maintained documents above.

## Known gaps

| Gap | Effect |
|---|---|
| CI on `main` is not stable | On 2026-12-20 one UI test, `testFavoriteControlsStayLocalAndShareAccessibleStateAcrossEveryPresentation`, failed on the hosted runner, although the previous run with the same app code passed |
| No screenshots | The offline fixtures show placeholders, and the images of the public API belong to their owners |
| No standalone `.xctestplan` | Repetition and locale settings are not configurable as a plan |
| No disk cache, Episode detail or Episode filtering | Deliberate scope limits, explained in the [specification](docs/01-Specification.md) |

## Project status

Version 0.1 is a manually published educational source snapshot, complete within its documented learning scope.
It is not an App Store-ready application and makes no production support commitment.
Distribution signing, deployment pipelines, analytics, and production operations are outside the scope of this demo.

## Author

Built by [@dsprogramming](https://github.com/dsprogramming).
The approach to rules, hooks and tests is described in the [Mobile Team Handbook](https://github.com/dsprogramming/mobile-team-handbook).

## License and attribution

Source code and project documentation are available under the [MIT License](LICENSE): Copyright © 2026 Oleksandr Abakumov.

Names and data returned by the public API remain the property of their respective owners.
This independent educational demo is not affiliated with or endorsed by the API or media rights holders.
