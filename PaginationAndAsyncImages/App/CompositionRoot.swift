import SwiftUI

@MainActor
struct CompositionRoot: View {
    private enum TabSelection: Hashable {
        case characters
        case episodes
    }

    @State private var container = AppContainer()
    @State private var selectedTab = TabSelection.characters

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("characters.title", systemImage: "person.3", value: .characters) {
                CharacterListView(viewModel: container.characterListViewModel)
            }
            .accessibilityIdentifier(TabAccessibilityIdentifier.characters)

            Tab("episodes.title", systemImage: "tv", value: .episodes) {
                EpisodeListView(viewModel: container.episodeListViewModel)
            }
            .accessibilityIdentifier(TabAccessibilityIdentifier.episodes)
        }
        .background(
            TabBarAccessibilityIdentifierInstaller(
                identifiers: TabAccessibilityIdentifier.all
            )
        )
        .environment(\.imageLoader, container.imageLoader)
    }
}

private extension CompositionRoot {
    enum TabAccessibilityIdentifier {
        static let characters = "characters-tab"
        static let episodes = "episodes-tab"

        static let all = [characters, episodes]
    }
}
