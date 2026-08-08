@MainActor
protocol CharacterListLayoutPreferenceStore {
    func load() -> CharacterListLayout?
    func save(_ layout: CharacterListLayout)
}
