import Foundation
import SwiftUI

@MainActor
struct CompositionRoot: View {
    @State private var characterListViewModel: CharacterListViewModel
    @State private var imageLoader: ImageLoader

    init() {
        let session = URLSession(configuration: .default)
        let service: any CharacterService
        if ProcessInfo.processInfo.arguments.contains("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE") {
            service = LaunchArgumentCharacterService()
        } else {
            let client = APIClient(baseURL: Self.apiBaseURL, session: session)
            service = RemoteCharacterService(client: client)
        }
        _characterListViewModel = State(initialValue: CharacterListViewModel(service: service))
        _imageLoader = State(initialValue: ImageLoader(session: session))
    }

    var body: some View {
        TabView {
            Tab("characters.title", systemImage: "person.3") {
                CharacterListView(viewModel: characterListViewModel)
            }
            .accessibilityIdentifier("characters-tab")

            Tab("episodes.title", systemImage: "tv") {
                EpisodesView()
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
