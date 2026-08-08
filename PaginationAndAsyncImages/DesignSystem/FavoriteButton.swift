import SwiftUI

struct FavoriteButton: View {
    let isFavorite: Bool
    let accessibilityIdentifier: String
    let action: () -> Void

    var symbolName: String {
        isFavorite ? "star.fill" : "star"
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbolName)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(
            String(localized: isFavorite ? "character-favorite.remove" : "character-favorite.add")
        )
        .accessibilityValue(
            String(
                localized: isFavorite
                    ? "character-favorite.symbol.filled"
                    : "character-favorite.symbol.empty"
            )
        )
        .accessibilityIdentifier(accessibilityIdentifier)
        .accessibilityAddTraits(isFavorite ? .isSelected : [])
    }
}
