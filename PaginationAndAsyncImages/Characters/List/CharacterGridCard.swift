import SwiftUI

struct CharacterGridCard: View {
    let item: CharacterListItemViewState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RemoteImage(url: item.imageURL)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(.rect(cornerRadius: 12))
                .accessibilityHidden(true)

            Text(item.name)
                .font(.headline)
                .lineLimit(2)

            Text(item.species)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text(item.statusTitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityIdentifier(item.accessibilityIdentifier)
    }
}
