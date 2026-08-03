# Pagination & Async Images

The project was generated from the historical specification [`docs/spec.md`](docs/spec.md).

| Setting | Value |
| --- | --- |
| Bundle ID | `com.dsprogramming.paginationandasyncimages` |
| UI framework | swiftui |
| Minimum iOS | 18.0 |
| Swift | 6.0 |

## Codex development

Repository instructions live in [`AGENTS.md`](AGENTS.md).
The implementation sequence and persistent progress live in [`docs/07-Development-Plan.md`](docs/07-Development-Plan.md).
To continue the project in a new Codex session, use the command **“Implement the next development-plan step.”**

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
