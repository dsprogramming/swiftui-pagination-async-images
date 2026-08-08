import SwiftUI

struct CharacterGridCard: View {
    let item: CharacterListItemViewState
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onSelect) {
                characterContent
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.accessibilityLabel)
            .accessibilityIdentifier(item.accessibilityIdentifier)

            FavoriteButton(
                isFavorite: item.isFavorite,
                accessibilityIdentifier: "character-favorite-grid-\(item.id)",
                action: onToggleFavorite
            )
            .buttonStyle(.borderless)
            .background(.regularMaterial, in: .circle)
            .padding(8)
        }
    }

    private var characterContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            RemoteImage(url: item.imageURL)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .accessibilityHidden(true)

            Text(item.name)
                .font(.headline)

            Text(item.species)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(item.statusTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
