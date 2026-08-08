import Foundation
import SwiftUI

struct CharacterRow: View {
    let item: CharacterListItemViewState
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onSelect) {
                characterContent
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.accessibilityLabel)
            .accessibilityIdentifier(item.accessibilityIdentifier)

            FavoriteButton(
                isFavorite: item.isFavorite,
                accessibilityIdentifier: "character-favorite-list-\(item.id)",
                action: onToggleFavorite
            )
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
    }

    private var characterContent: some View {
        HStack(alignment: .top, spacing: 12) {
            RemoteImage(url: item.imageURL)
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 8))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.headline)

                Text(item.species)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                Text(item.statusTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
