@MainActor
protocol CharacterFavoriteStore {
    func load() -> Set<Int>
    func save(_ favoriteCharacterIDs: Set<Int>)
}
