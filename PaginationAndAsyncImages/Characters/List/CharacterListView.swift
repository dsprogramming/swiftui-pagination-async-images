import SwiftUI

@MainActor
struct CharacterListView: View {
    private static let prefetchDistance = 0

    let viewModel: CharacterListViewModel

    var body: some View {
        NavigationStack {
            Group {
                switch viewModel.state {
                case .loadingFirst:
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case let .failedFirst(error):
                    ErrorStateView(
                        message: error.userFacingMessage,
                        retry: viewModel.retry
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .loaded, .loadingNext, .failedNext, .endOfFeed:
                    feed
                }
            }
            .navigationDestination(for: Character.self) { character in
                CharacterDetailView(character: character)
            }
            .navigationTitle(String(localized: "characters.title"))
        }
        .task {
            viewModel.loadFirstPage()
        }
    }

    private var feed: some View {
        List {
            ForEach(viewModel.items) { character in
                NavigationLink(value: character) {
                    CharacterRow(character: character)
                }
                    .onAppear {
                        if isPaginationTrigger(for: character) {
                            viewModel.loadNextPageIfNeeded()
                        }
                    }
            }

            footer
        }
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
                message: error.userFacingMessage,
                retry: viewModel.retry
            )
        case .loadingFirst, .loaded, .failedFirst, .endOfFeed:
            EmptyView()
        }
    }

    private func isPaginationTrigger(for character: Character) -> Bool {
        guard viewModel.items.count > Self.prefetchDistance else {
            return false
        }

        let triggerIndex = viewModel.items.index(
            viewModel.items.endIndex,
            offsetBy: -1 - Self.prefetchDistance
        )
        return character.id == viewModel.items[triggerIndex].id
    }
}
