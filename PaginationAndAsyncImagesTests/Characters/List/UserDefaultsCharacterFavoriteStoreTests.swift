import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("UserDefaultsCharacterFavoriteStore")
@MainActor
struct UserDefaultsCharacterFavoriteStoreTests {
    private static let favoriteCharacterIDsKey = "character-favorites.ids"

    @Test("favorite identifiers round trip through an isolated UserDefaults suite")
    func favoriteIdentifiersRoundTrip() throws {
        try withIsolatedUserDefaults { userDefaults, _ in
            UserDefaultsCharacterFavoriteStore(userDefaults: userDefaults).save([42, 7])

            let restoredStore = UserDefaultsCharacterFavoriteStore(userDefaults: userDefaults)

            #expect(restoredStore.load() == [7, 42])
        }
    }

    @Test("the store persists only one sorted identifier array")
    func storePersistsOnlyIdentifiers() throws {
        try withIsolatedUserDefaults { userDefaults, suiteName in
            UserDefaultsCharacterFavoriteStore(userDefaults: userDefaults).save([42, 7])

            let persistedDomain = try #require(userDefaults.persistentDomain(forName: suiteName))
            let persistedIdentifiers = try #require(
                persistedDomain[Self.favoriteCharacterIDsKey] as? [Int]
            )

            #expect(Set(persistedDomain.keys) == [Self.favoriteCharacterIDsKey])
            #expect(persistedIdentifiers == [7, 42])
        }
    }

    @Test("invalid persisted values are ignored without leaking malformed state")
    func invalidPersistedValuesAreIgnored() throws {
        try withIsolatedUserDefaults { userDefaults, _ in
            userDefaults.set([7, "not-an-identifier"], forKey: Self.favoriteCharacterIDsKey)

            let store = UserDefaultsCharacterFavoriteStore(userDefaults: userDefaults)

            #expect(store.load() == [7])

            userDefaults.set(
                ["identifiers": [7]],
                forKey: Self.favoriteCharacterIDsKey
            )

            #expect(store.load().isEmpty)
        }
    }

    @Test("isolated suites do not leak favorite identifiers into one another")
    func isolatedSuitesDoNotLeakFavorites() throws {
        try withIsolatedUserDefaults { firstUserDefaults, _ in
            try withIsolatedUserDefaults { secondUserDefaults, _ in
                UserDefaultsCharacterFavoriteStore(userDefaults: firstUserDefaults).save([7])

                let firstStore = UserDefaultsCharacterFavoriteStore(
                    userDefaults: firstUserDefaults
                )
                let secondStore = UserDefaultsCharacterFavoriteStore(
                    userDefaults: secondUserDefaults
                )

                #expect(firstStore.load() == [7])
                #expect(secondStore.load().isEmpty)
            }
        }
    }

    private func withIsolatedUserDefaults<Result>(
        _ operation: (UserDefaults, String) throws -> Result
    ) throws -> Result {
        let suiteName = "UserDefaultsCharacterFavoriteStoreTests.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        return try operation(userDefaults, suiteName)
    }
}
