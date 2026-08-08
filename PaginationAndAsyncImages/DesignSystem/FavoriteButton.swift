import SwiftUI

struct FavoriteButton: View {
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "star.fill" : "star")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(
            String(localized: isFavorite ? "character-favorite.remove" : "character-favorite.add")
        )
    }
}
