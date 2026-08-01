import Testing
@testable import PaginationAndAsyncImages

struct PaginationAndAsyncImagesTests {
    @Test("app display name is not empty")
    func displayNameIsNotEmpty() {
        #expect(!AppInfo.displayName.isEmpty)
    }

    @Test("bundle identifier matches the specification")
    func bundleIdentifierMatchesSpec() {
        #expect(AppInfo.bundleIdentifier == "com.dsprogramming.paginationandasyncimages")
    }
}
