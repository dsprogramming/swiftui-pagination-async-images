import Foundation

@MainActor
final class UserDefaultsCharacterFavoriteStore: CharacterFavoriteStore {
    private static let favoriteCharacterIDsKey = "character-favorites.ids"

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func load() -> Set<Int> {
        Set(
            userDefaults.array(forKey: Self.favoriteCharacterIDsKey)?.compactMap { $0 as? Int } ?? []
        )
    }

    func save(_ favoriteCharacterIDs: Set<Int>) {
        userDefaults.set(favoriteCharacterIDs.sorted(), forKey: Self.favoriteCharacterIDsKey)
    }
}
