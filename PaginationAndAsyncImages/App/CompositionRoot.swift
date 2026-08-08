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
        let episodeService: any EpisodeService
        let layoutPreferenceStore = UserDefaultsCharacterListLayoutPreferenceStore()
        let favoriteStore = UserDefaultsCharacterFavoriteStore()
        if ProcessInfo.processInfo.arguments.contains("USE_LAUNCH_ARGUMENT_FIXTURE_SERVICES") {
            characterService = LaunchArgumentCharacterService()
            episodeService = LaunchArgumentEpisodeService()
        } else {
            let client = APIClient(baseURL: Self.apiBaseURL, session: session)
            characterService = RemoteCharacterService(client: client)
            episodeService = RemoteEpisodeService(client: client)
        }
        _characterListViewModel = State(
            initialValue: CharacterListViewModel(
                service: characterService,
                layoutPreferenceStore: layoutPreferenceStore,
                favoriteStore: favoriteStore
            )
        )
        _episodeListViewModel = State(initialValue: EpisodeListViewModel(service: episodeService))
        _imageLoader = State(initialValue: ImageLoader(session: session))
    }

    var body: some View {
        TabView {
            Tab("characters.title", systemImage: "person.3") {
                CharacterListView(viewModel: characterListViewModel)
            }
            .accessibilityIdentifier("characters-tab")

            Tab("episodes.title", systemImage: "tv") {
                EpisodeListView(viewModel: episodeListViewModel)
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
