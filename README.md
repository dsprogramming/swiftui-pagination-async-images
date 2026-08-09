# Pagination & Async Images

The completed project was generated from the historical specification
[`docs/spec.md`](docs/spec.md), then extended through the maintained 24-step plan. It
contains independent paginated Character and Episode tabs, Character list/grid
presentation, server-side Character filtering and search, layout persistence, local
favorite identifiers, and a custom deduplicating image pipeline.

| Setting | Value |
| --- | --- |
| Bundle ID | `com.dsprogramming.paginationandasyncimages` |
| UI framework | swiftui |
| Minimum iOS | 18.0 |
| Swift | 6.0 |

## Codex development

Repository instructions live in [`AGENTS.md`](AGENTS.md).
The implementation sequence and persistent progress live in [`docs/07-Development-Plan.md`](docs/07-Development-Plan.md).
Steps 0–23 are complete. The command **“Implement the next development-plan step.”**
therefore reports that no implementation step remains; follow-on work must be scoped as
maintenance or as a documented new version.

Trusted project configuration, read-only specialist reviewers, command rules, hooks,
and project skills are documented in
[`docs/08-Codex-CLI-Infrastructure.md`](docs/08-Codex-CLI-Infrastructure.md). Review the
checked-in Codex files before trusting the checkout. The complete offline handoff is:

```bash
./.agents/skills/verify-project/scripts/verify.sh
```

## How to run

```bash
open PaginationAndAsyncImages.xcodeproj
```

Or build from the terminal:

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages -destination 'generic/platform=iOS Simulator' build
```

## Tests

```bash
xcodebuild -project PaginationAndAsyncImages.xcodeproj -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone Air' test
```

## Adding files

The targets are wired up as file-system synchronized groups (Xcode 16+).
It is enough to drop a new `.swift` file into the `PaginationAndAsyncImages/` folder — Xcode picks it up on its own, and `.xcodeproj` does not need editing.

## Documentation

Project documentation lives in [`docs/`](docs/README.md).
