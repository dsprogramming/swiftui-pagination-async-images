import Foundation

struct EpisodeListItemViewState: Identifiable, Equatable, Sendable {
    let id: Int
    let episodeText: String
    let title: String
    let airDate: String

    init(episode: Episode) {
        id = episode.id
        title = episode.name
        airDate = episode.airDate
        episodeText = String(
            format: String(localized: "episode-list-item.code"),
            locale: .current,
            episode.episodeCode
        )
    }
}
