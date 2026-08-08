import SwiftUI

struct EpisodeRow: View {
    let episode: EpisodeListItemViewState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    episodeCode
                    Spacer()
                    airDate
                }

                VStack(alignment: .leading, spacing: 4) {
                    episodeCode
                    airDate
                }
            }

            Text(episode.title)
                .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(episode.accessibilityLabel)
        .accessibilityIdentifier(episode.accessibilityIdentifier)
    }

    private var episodeCode: some View {
        Text(episode.episodeText)
            .font(.subheadline.weight(.semibold))
    }

    private var airDate: some View {
        Text(episode.airDate)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }
}
