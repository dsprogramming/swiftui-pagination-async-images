import SwiftUI

struct CharacterDetailView: View {
    let character: Character
    let isFavorite: Bool
    let toggleFavorite: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                RemoteImage(url: character.imageURL)
                    .frame(maxWidth: .infinity)
                    .frame(height: 320)
                    .clipShape(.rect(cornerRadius: 16))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 16) {
                    Text(character.name)
                        .font(.largeTitle.bold())

                    DetailField(
                        title: String(localized: "character-detail.species"),
                        value: character.species
                    )
                    DetailField(
                        title: String(localized: "character-detail.gender"),
                        value: character.gender
                    )
                    DetailField(
                        title: String(localized: "character-detail.status"),
                        value: statusTitle
                    )
                    DetailField(
                        title: String(localized: "character-detail.origin"),
                        value: character.origin.name
                    )
                    DetailField(
                        title: String(localized: "character-detail.location"),
                        value: character.location.name
                    )
                }
            }
            .padding()
        }
        .navigationTitle(character.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                FavoriteButton(
                    isFavorite: isFavorite,
                    accessibilityIdentifier: "character-favorite-detail-\(character.id)",
                    action: toggleFavorite
                )
            }
        }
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
