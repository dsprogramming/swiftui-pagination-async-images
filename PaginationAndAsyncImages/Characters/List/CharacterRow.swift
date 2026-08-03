import Foundation
import SwiftUI

struct CharacterRow: View {
    let item: CharacterListItemViewState

    var body: some View {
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
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.accessibilityLabel)
        .accessibilityIdentifier(item.accessibilityIdentifier)
    }
}
