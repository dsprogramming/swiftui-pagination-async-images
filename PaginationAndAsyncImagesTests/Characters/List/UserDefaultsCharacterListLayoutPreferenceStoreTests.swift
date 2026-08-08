import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("UserDefaultsCharacterListLayoutPreferenceStore")
@MainActor
struct UserDefaultsCharacterListLayoutPreferenceStoreTests {
    private static let selectedLayoutKey = "character-list.selected-layout"

    @Test("a first launch defaults the character presentation to List")
    func firstLaunchDefaultsToList() throws {
        try withIsolatedUserDefaults { userDefaults in
            let viewModel = makeViewModel(userDefaults: userDefaults)

            #expect(viewModel.layout == .list)
        }
    }

    @Test("a saved Grid preference is restored before the view model is presented")
    func savedGridIsRestored() throws {
        try withIsolatedUserDefaults { userDefaults in
            UserDefaultsCharacterListLayoutPreferenceStore(userDefaults: userDefaults).save(.grid)

            let viewModel = makeViewModel(userDefaults: userDefaults)

            #expect(viewModel.layout == .grid)
        }
    }

    @Test("saving a new layout replaces the previously saved value")
    func savingNewLayoutReplacesSavedValue() throws {
        try withIsolatedUserDefaults { userDefaults in
            let store = UserDefaultsCharacterListLayoutPreferenceStore(userDefaults: userDefaults)
            store.save(.grid)
            store.save(.list)

            let restoredStore = UserDefaultsCharacterListLayoutPreferenceStore(
                userDefaults: userDefaults
            )

            #expect(restoredStore.load() == .list)
        }
    }

    @Test("an invalid saved value falls back to List")
    func invalidSavedValueFallsBackToList() throws {
        try withIsolatedUserDefaults { userDefaults in
            userDefaults.set("columns", forKey: Self.selectedLayoutKey)

            let viewModel = makeViewModel(userDefaults: userDefaults)

            #expect(viewModel.layout == .list)
        }
    }

    @Test("isolated suites do not leak layout preferences into one another")
    func isolatedSuitesDoNotLeakPreferences() throws {
        try withIsolatedUserDefaults { firstUserDefaults in
            try withIsolatedUserDefaults { secondUserDefaults in
                UserDefaultsCharacterListLayoutPreferenceStore(
                    userDefaults: firstUserDefaults
                ).save(.grid)

                let firstViewModel = makeViewModel(userDefaults: firstUserDefaults)
                let secondViewModel = makeViewModel(userDefaults: secondUserDefaults)

                #expect(firstViewModel.layout == .grid)
                #expect(secondViewModel.layout == .list)
            }
        }
    }

    private func makeViewModel(userDefaults: UserDefaults) -> CharacterListViewModel {
        CharacterListViewModel(
            service: FakeCharacterService(),
            layoutPreferenceStore: UserDefaultsCharacterListLayoutPreferenceStore(
                userDefaults: userDefaults
            ),
            favoriteStore: UserDefaultsCharacterFavoriteStore(userDefaults: userDefaults)
        )
    }

    private func withIsolatedUserDefaults<Result>(
        _ operation: (UserDefaults) throws -> Result
    ) throws -> Result {
        let suiteName = "UserDefaultsCharacterListLayoutPreferenceStoreTests.\(UUID().uuidString)"
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.removePersistentDomain(forName: suiteName)
        defer {
            userDefaults.removePersistentDomain(forName: suiteName)
        }
        return try operation(userDefaults)
    }
}
