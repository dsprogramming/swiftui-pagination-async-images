import Foundation

enum FixtureLoader {
    static func data(named name: String) throws -> Data {
        let bundle = Bundle(for: BundleToken.self)
        let fixtureURL = bundle.url(
            forResource: name,
            withExtension: "json",
            subdirectory: "Fixtures"
        ) ?? bundle.url(forResource: name, withExtension: "json")

        guard let fixtureURL else {
            throw LoadingError.missingFixture(name)
        }

        return try Data(contentsOf: fixtureURL)
    }

    private final class BundleToken: NSObject {}

    private enum LoadingError: Error {
        case missingFixture(String)
    }
}
