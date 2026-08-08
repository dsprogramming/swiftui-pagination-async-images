import Foundation
import SwiftUI

@MainActor
struct CompositionRoot: View {
    @State private var characterListViewModel: CharacterListViewModel
    @State private var episodeListViewModel: EpisodeListViewModel
    @State private var imageLoader: ImageLoader

    init() {
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.urlCache = nil
        sessionConfiguration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: sessionConfiguration)
        let characterService: any CharacterService
        let remoteEpisodeService: any EpisodeService
        if ProcessInfo.processInfo.arguments.contains("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE") {
            characterService = LaunchArgumentCharacterService()
            fatalError()
        } else {
            let client = APIClient(baseURL: Self.apiBaseURL, session: session)
            characterService = RemoteCharacterService(client: client)
            remoteEpisodeService = RemoteEpisodeService(client: client)
        }
        _characterListViewModel = State(initialValue: CharacterListViewModel(service: characterService))
        _episodeListViewModel = State(initialValue: EpisodeListViewModel(service: remoteEpisodeService))
        _imageLoader = State(initialValue: ImageLoader(session: session))
    }

    var body: some View {
        TabView {
            Tab("characters.title", systemImage: "person.3") {
                CharacterListView(viewModel: characterListViewModel)
            }
            .accessibilityIdentifier("characters-tab")

            Tab("episodes.title", systemImage: "tv") {
                EpisodesView(viewModel: episodeListViewModel)
            }
            .accessibilityIdentifier("episodes-tab")
        }
        .environment(\.imageLoader, imageLoader)
    }

    private static let apiBaseURL: URL = {
        guard let url = URL(string: "https://rickandmortyapi.com/api") else {
            preconditionFailure("The configured API base URL must be valid.")
        }
        return url
    }()
}
