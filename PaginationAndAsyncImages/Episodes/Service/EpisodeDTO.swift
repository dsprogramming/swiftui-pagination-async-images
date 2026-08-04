struct EpisodeDTO: Decodable, Sendable {
    private let id: Int
    private let name: String
    private let episode: String
    private let airDate: String
    private let characters: [String]

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case episode
        case airDate = "air_date"
        case characters
    }

    func model() -> Episode {
        Episode(
            id: id,
            name: name,
            episodeCode: episode,
            airDate: airDate
        )
    }
}
