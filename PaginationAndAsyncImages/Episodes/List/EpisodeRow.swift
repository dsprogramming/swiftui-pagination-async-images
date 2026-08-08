import SwiftUI

struct EpisodeRow: View {
    let episode: EpisodeListItemViewState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(episode.episodeText)
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(episode.airDate)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Text(episode.title)
                .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}
