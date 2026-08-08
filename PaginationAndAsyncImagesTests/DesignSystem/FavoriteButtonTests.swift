import Testing
@testable import PaginationAndAsyncImages

@Suite("FavoriteButton")
@MainActor
struct FavoriteButtonTests {
    @Test("an unselected favorite uses the empty star symbol")
    func unselectedFavoriteUsesEmptyStar() {
        let button = FavoriteButton(
            isFavorite: false,
            accessibilityIdentifier: "favorite-control",
            action: {}
        )

        #expect(button.symbolName == "star")
    }

    @Test("a selected favorite uses the filled star symbol")
    func selectedFavoriteUsesFilledStar() {
        let button = FavoriteButton(
            isFavorite: true,
            accessibilityIdentifier: "favorite-control",
            action: {}
        )

        #expect(button.symbolName == "star.fill")
    }
}
