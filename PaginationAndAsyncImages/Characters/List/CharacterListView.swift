import SwiftUI

@MainActor
struct CharacterListView: View {
    private static let prefetchDistance = 0

    @State private var path: [Character] = []

    let viewModel: CharacterListViewModel

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                switch viewModel.state {
                case .loadingFirst:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .failedFirst(error):
                    ErrorStateView(
                        message: ErrorMessageFactory.message(for: error),
                        retry: viewModel.retry
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .noResults:
                    NoResultsView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .loaded, .loadingNext, .refreshing, .failedNext, .endOfFeed:
                    feed
                }
            }
            .navigationDestination(for: Character.self) { character in
                CharacterDetailView(
                    character: character,
                    isFavorite: viewModel.isFavorite(characterID: character.id),
                    toggleFavorite: { viewModel.toggleFavorite(characterID: character.id) }
                )
            }
            .navigationTitle(String(localized: "characters.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(
                            String(localized: "character-list.status-filter-menu"),
                            selection: Binding(
                                get: { viewModel.filter },
                                set: { viewModel.selectFilter($0) }
                            )
                        ) {
                            Text(String(localized: "character-list.status-filter.all"))
                                .tag(CharacterStatusFilter.all)

                            Text(String(localized: "character-list.status-filter.alive"))
                                .tag(CharacterStatusFilter.alive)

                            Text(String(localized: "character-list.status-filter.dead"))
                                .tag(CharacterStatusFilter.dead)

                            Text(String(localized: "character-list.status-filter.unknown"))
                                .tag(CharacterStatusFilter.unknown)
                        }
                    } label: {
                        Label(
                            String(localized: "character-list.status-filter-menu"),
                            systemImage: "line.3.horizontal.decrease.circle"
                        )
                    }
                    .accessibilityIdentifier("character-status-filter-menu")
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(
                            String(localized: "character-list.layout-menu"),
                            selection: Binding(
                                get: { viewModel.layout },
                                set: { viewModel.selectLayout($0) }
                            )
                        ) {
                            Text(String(localized: "character-list.layout.list"))
                                .tag(CharacterListLayout.list)

                            Text(String(localized: "character-list.layout.grid"))
                                .tag(CharacterListLayout.grid)
                        }
                    } label: {
                        Label(
                            String(localized: "character-list.layout-menu"),
                            systemImage: viewModel.layoutToolbarSymbolName
                        )
                    }
                    .accessibilityIdentifier("character-layout-menu")
                }
            }
        }
        .toolbar(path.isEmpty ? .visible : .hidden, for: .tabBar)
        .searchable(
            text: Binding(
                get: { viewModel.searchText },
                set: { viewModel.updateSearchText($0) }
            ),
            prompt: Text(String(localized: "character-list.search.prompt"))
        )
        .task {
            viewModel.loadFirstPage()
        }
    }

    @ViewBuilder
    private var feed: some View {
        switch viewModel.layout {
        case .list:
            listFeed
        case .grid:
            gridFeed
        }
    }

    private var listFeed: some View {
        List {
            ForEach(viewModel.itemViewStates) { item in
                CharacterRow(
                    item: item,
                    onSelect: { path.append(item.character) },
                    onToggleFavorite: { viewModel.toggleFavorite(characterID: item.id) }
                )
                .onAppear {
                    viewModel.itemDidAppear(item)
                }
            }

            footer
        }
        .accessibilityIdentifier("character-list")
        .refreshable {
            await viewModel.refresh()
        }
    }

    private var gridFeed: some View {
        ScrollView {
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .top),
                    GridItem(.flexible(), alignment: .top)
                ],
                spacing: 16
            ) {
                ForEach(viewModel.itemViewStates) { item in
                    CharacterGridCard(
                        item: item,
                        onSelect: { path.append(item.character) },
                        onToggleFavorite: { viewModel.toggleFavorite(characterID: item.id) }
                    )
                    .onAppear {
                        viewModel.itemDidAppear(item)
                    }
                }
            }
            .padding()

            footer
        }
        .accessibilityIdentifier("character-grid")
        .refreshable {
            await viewModel.refresh()
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch viewModel.state {
        case .loadingNext:
            LoadingFooter()
        case let .failedNext(error):
            ErrorStateView(
                message: ErrorMessageFactory.message(for: error),
                retry: viewModel.retry
            )
        case .loadingFirst, .loaded, .refreshing, .failedFirst, .noResults, .endOfFeed:
            EmptyView()
        }
    }
}
