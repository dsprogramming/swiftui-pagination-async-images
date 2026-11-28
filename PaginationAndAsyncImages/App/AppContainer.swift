import Foundation

/// Owns the dependencies for one `WindowGroup` scene at the composition boundary.
///
/// `CompositionRoot` retains one instance in SwiftUI state, so recreating the root view
/// value never recreates the session, services, view models, or shared image loader.
@MainActor
final class AppContainer {
    let characterListViewModel: CharacterListViewModel
    let episodeListViewModel: EpisodeListViewModel
    let imageLoader: ImageLoader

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

        characterListViewModel = CharacterListViewModel(
            service: characterService,
            layoutPreferenceStore: layoutPreferenceStore,
            favoriteStore: favoriteStore
        )
        episodeListViewModel = EpisodeListViewModel(service: episodeService)
        imageLoader = ImageLoader(session: session)
    }

    private static let apiBaseURL: URL = {
        guard let url = URL(string: "https://rickandmortyapi.com/api") else {
            preconditionFailure("The configured API base URL must be valid.")
        }
        return url
    }()
}
