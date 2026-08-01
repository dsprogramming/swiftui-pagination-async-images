# Pagination & Async Images

The project was generated from the specification `PaginationAndAsyncImages.md`.

| Setting | Value |
| --- | --- |
| Bundle ID | `com.dsprogramming.paginationandasyncimages` |
| UI framework | swiftui |
| Minimum iOS | 18.0 |
| Swift | 6.0 |

## How to run

```bash
open PaginationAndAsyncImages.xcodeproj
```

Or build from the terminal:

```bash
xcodebuild -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone 17' build
```

## Tests

```bash
xcodebuild -scheme PaginationAndAsyncImages -destination 'platform=iOS Simulator,name=iPhone 17' test
```

## Adding files

The targets are wired up as file-system synchronized groups (Xcode 16+).
It is enough to drop a new `.swift` file into the `PaginationAndAsyncImages/` folder — Xcode picks it up on its own, and `.xcodeproj` does not need editing.

## Documentation

Project documentation lives in [`docs/`](docs/README.md).
