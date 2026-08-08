import Foundation

struct EpisodeListItemViewState: Identifiable, Equatable, Sendable {
    let id: Int
    let episodeText: String
    let title: String
    let airDate: String
    let accessibilityLabel: String
    let accessibilityIdentifier: String

    init(episode: Episode) {
        id = episode.id
        title = episode.name
        airDate = episode.airDate
        episodeText = String(
            format: String(localized: "episode-list-item.code"),
            locale: .current,
            episode.episodeCode
        )
        accessibilityLabel = String(
            format: String(localized: "episode-list-item.accessibility-label"),
            locale: .current,
            episodeText,
            episode.name,
            episode.airDate
        )
        accessibilityIdentifier = "episode-list-item-\(episode.id)"
    }
}
