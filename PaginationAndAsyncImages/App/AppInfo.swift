import Foundation

/// App metadata baked in by the generator from the `PaginationAndAsyncImages.md` specification.
/// Extracted into a type of its own so it can be shown in the UI and asserted on in tests.
enum AppInfo {
    static let displayName = String(localized: "app.display-name")
    static let bundleIdentifier = "com.dsprogramming.paginationandasyncimages"
}
