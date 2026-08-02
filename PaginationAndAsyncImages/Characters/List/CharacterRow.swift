import SwiftUI

struct CharacterRow: View {
    let character: Character

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RemoteImage(url: character.imageURL)
                .frame(width: 56, height: 56)
                .clipShape(.rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text(character.name)
                    .font(.headline)
                Text(character.species)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(statusTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var statusTitle: String {
        switch character.status {
        case .alive:
            String(localized: "character.status.alive")
        case .dead:
            String(localized: "character.status.dead")
        case .unknown:
            String(localized: "character.status.unknown")
        }
    }
}
