import Foundation
import SwiftUI

@MainActor
struct CompositionRoot: View {
    @State private var viewModel: CharacterListViewModel

    init() {
        let service: any CharacterService
        if ProcessInfo.processInfo.arguments.contains("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE") {
            service = LaunchArgumentCharacterService()
        } else {
            let session = URLSession(configuration: .default)
            let client = APIClient(baseURL: Self.apiBaseURL, session: session)
            service = RemoteCharacterService(client: client)
        }
        _viewModel = State(initialValue: CharacterListViewModel(service: service))
    }

    var body: some View {
        CharacterListView(viewModel: viewModel)
    }

    private static let apiBaseURL: URL = {
        guard let url = URL(string: "https://rickandmortyapi.com/api") else {
            preconditionFailure("The configured API base URL must be valid.")
        }
        return url
    }()
}
