import Foundation

@MainActor
final class UserDefaultsCharacterListLayoutPreferenceStore: CharacterListLayoutPreferenceStore {
    private static let selectedLayoutKey = "character-list.selected-layout"

    private let userDefaults: UserDefaults

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func load() -> CharacterListLayout? {
        guard let rawValue = userDefaults.string(forKey: Self.selectedLayoutKey) else {
            return nil
        }
        return CharacterListLayout(rawValue: rawValue)
    }

    func save(_ layout: CharacterListLayout) {
        userDefaults.set(layout.rawValue, forKey: Self.selectedLayoutKey)
    }
}
