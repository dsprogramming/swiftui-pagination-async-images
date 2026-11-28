<div align="center">

# Pagination & Async Images

### An educational SwiftUI and Codex engineering sample

![Version](https://img.shields.io/badge/version-0.1-5B5BD6)
![iOS](https://img.shields.io/badge/iOS-18.0%2B-111111)
![Swift](https://img.shields.io/badge/Swift-6.0-F05138)
![License](https://img.shields.io/badge/license-MIT-2EA44F)

**Version 0.1 · Sample project · Not a production product**

</div>

`Pagination & Async Images` is a completed learning project that makes the difficult
parts visible: paginated state machines, Swift concurrency and cancellation, a custom
deduplicating image pipeline, deterministic offline tests, and repository-owned Codex
workflows. It uses a public character-and-episode API as an educational data source.

## What the sample demonstrates

| Area | Included behavior |
|---|---|
| Characters | Paginated list and width-adaptive grid, detail navigation, status filtering, debounced name search, and local favorites |
| Episodes | An independent paginated tab with retained state |
| Images | URL normalization, bounded memory cache, request deduplication, reference-counted cancellation, and retry UI |
| Concurrency | Swift 6 strict concurrency, explicit isolation, cancellation checkpoints, stale-response rejection, and retained task ownership |
| Persistence | Character layout preference and favorite identifiers only; remote feed state remains process-local |
| Quality | Catalog-backed UI strings, accessibility identifiers and labels, warnings as errors, unit tests, and offline UI tests |

The app intentionally does **not** include disk caching, offline feed persistence,
Episode filtering or detail, a second language, third-party networking/image libraries,
or a generic paginator. Those boundaries keep the sample focused and are documented in
the maintained specification and ADRs.

## Codex engineering lab

This repository uses the practical Codex extension points that serve the project. Each
one is checked in, documented, and tested; personal credentials and machine-specific
configuration are deliberately excluded.

| Codex technology | Repository implementation | Purpose |
|---|---|---|
| Agent instructions | [`AGENTS.md`](AGENTS.md) | Defines language, documentation routing, scope, quality rules, verification, and Git handoff behavior |
| Project settings | [`.codex/config.toml`](.codex/config.toml) | Enables trusted project hooks and bounded multi-agent support without overriding a developer's model, sandbox, or credentials |
| Rules | [`.codex/rules/project.rules`](.codex/rules/project.rules) | Allows known read-only/build commands, prompts before publication, and blocks unsafe Git command families |
| Hooks | [`.codex/hooks.json`](.codex/hooks.json) and [`.codex/hooks/`](.codex/hooks/) | Applies a fail-closed pre-command safety policy and post-edit whitespace feedback |
| Custom subagents | [`.codex/agents/`](.codex/agents/) | Supplies read-only Swift-concurrency, test-isolation, and documentation reviewers |
| Skills | [`.agents/skills/`](.agents/skills/) | Packages the one-step workflow, parallel change review, and complete offline verification |
| Tools and commands | [Codex infrastructure guide](docs/08-Codex-CLI-Infrastructure.md#8-relevant-cli-and-interactive-commands) | Uses Codex shell/patch tooling with Git, Python policy tests, and canonical `xcodebuild` commands |
| Verification | [`verify.sh`](.agents/skills/verify-project/scripts/verify.sh) | Runs Git checks, Codex policy tests, the fixture-service gate, build, all unit/UI tests, and warning classification |

This is not a claim that every Codex capability belongs in every repository. MCP
servers, plugins, hosted integrations, automations, and a costly automatic stop hook are
omitted because this sample has no credentialed service boundary that requires them.
The rationale and rollback instructions are in the
[Codex CLI infrastructure guide](docs/08-Codex-CLI-Infrastructure.md).

## Run the app

Requirements:

- macOS with Xcode capable of building Swift 6 and iOS 18 applications;
- an `iPhone Air` simulator for the exact canonical test command;
- no third-party package installation.

```bash
git clone https://github.com/<your-github-username>/PaginationAndAsyncImages-Codex.git
cd PaginationAndAsyncImages-Codex
open PaginationAndAsyncImages.xcodeproj
```

Or build from the terminal:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj \
    -scheme PaginationAndAsyncImages \
    -destination 'generic/platform=iOS Simulator' \
    build
```

## Run Codex with the project

Review [`AGENTS.md`](AGENTS.md), [`.codex/`](.codex/), and
the [project skills](.agents/skills/) before trusting a checkout. Then start an
interactive session from the repository root:

```bash
codex
```

Useful interactive commands and prompts:

```text
/skills
/hooks
/agent

Use $verify-project before the Git handoff.
Use $review-change to review main..HEAD.
Use $next-step to implement the next development-plan step.
```

The last prompt implements the next unchecked development-plan step. Steps 0–23 are
complete and Step 24 is the current planned extension. A non-interactive audit can be
started with:

```bash
codex exec 'Use $verify-project to run the complete offline verification workflow.'
```

Shell completion is a **per-developer CLI installation detail**, not repository state.
For example, each Zsh user can generate their own completion file with
`codex completion zsh`; cloning this repository does not and should not edit their
`~/.zshrc`. See the
[user-level configuration boundary](docs/08-Codex-CLI-Infrastructure.md#1-user-level-and-repository-level-configuration).

## Verify everything

The single offline verification entry point is:

```bash
./.agents/skills/verify-project/scripts/verify.sh
```

It refuses to proceed to the complete suite if the project-policy or offline-fixture
gate fails. Tests never use the live API.

## Documentation map

- **Repository**
  - [`README.md`](README.md) — public project overview and quick start
  - [`AGENTS.md`](AGENTS.md) — agent operating contract
  - [`LICENSE`](LICENSE) — MIT license
  - **[`docs/`](docs/README.md)** — documentation root
    - [`README.md`](docs/README.md) — maintained documentation index
    - [`01-Specification.md`](docs/01-Specification.md) — scope, screens, behavior rules, and quality bar
    - [`02-API-Contract.md`](docs/02-API-Contract.md) — endpoints, DTO mapping, cursor, and error pipeline
    - [`03-Architecture.md`](docs/03-Architecture.md) — layers, concurrency, engineering standards, and ADRs
    - [`04-Pagination.md`](docs/04-Pagination.md) — feed state machines, triggers, refresh, retry, and race cases
    - [`05-Image-Loading.md`](docs/05-Image-Loading.md) — cache, deduplication, cancellation, and `RemoteImage`
    - [`06-Testing.md`](docs/06-Testing.md) — deterministic seams, offline policy, and coverage map
    - [`07-Development-Plan.md`](docs/07-Development-Plan.md) — completed Steps 0–23, planned Step 24, and technical-debt registry
    - [`08-Codex-CLI-Infrastructure.md`](docs/08-Codex-CLI-Infrastructure.md) — settings, rules, hooks, agents, skills, commands, and security
    - [`spec.md`](docs/spec.md) — historical skeleton input; superseded by the maintained documents

Start with the [documentation index](docs/README.md) for product behavior, or the
[Codex infrastructure guide](docs/08-Codex-CLI-Infrastructure.md) for the educational
agent setup.

## Project status

Version 0.1 is complete within its documented educational scope. The public-release
audit passed **151 offline tests**: 139 unit tests and 12 UI tests, with zero failures
and no app-source, compiler, or Swift-concurrency warnings.
This is a source sample, not an App Store-ready application: it intentionally has no
distribution signing configuration, deployment pipeline, analytics, or production
support commitment.

## License and attribution

Source code and project documentation are available under the [MIT License](LICENSE):
Copyright © 2026 Oleksandr Abakumov.

Names and data returned by the public API remain the property of their respective
owners. This independent educational sample is not affiliated with or endorsed by the
API or media rights holders.
