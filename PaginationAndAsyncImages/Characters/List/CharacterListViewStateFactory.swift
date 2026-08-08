struct CharacterListViewStateFactory {
    func makeItemViewStates(
        from characters: [Character],
        favoriteCharacterIDs: Set<Int>
    ) -> [CharacterListItemViewState] {
        characters.map { character in
            CharacterListItemViewState(
                character: character,
                isFavorite: favoriteCharacterIDs.contains(character.id)
            )
        }
    }
}
