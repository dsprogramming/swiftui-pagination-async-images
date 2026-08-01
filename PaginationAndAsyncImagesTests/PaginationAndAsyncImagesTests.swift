import Testing
@testable import PaginationAndAsyncImages

struct PaginationAndAsyncImagesTests {
    @Test("Назва застосунку не порожня")
    func displayNameIsNotEmpty() {
        #expect(!AppInfo.displayName.isEmpty)
    }

    @Test("Bundle identifier збігається зі специфікацією")
    func bundleIdentifierMatchesSpec() {
        #expect(AppInfo.bundleIdentifier == "com.dsprogramming.paginationandasyncimages")
    }
}
