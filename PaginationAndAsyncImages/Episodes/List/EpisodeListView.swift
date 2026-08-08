import SwiftUI

@MainActor
struct EpisodeListView: View {
    let viewModel: EpisodeListViewModel

    var body: some View {
        NavigationStack {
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
                case .loaded, .loadingNext, .refreshing, .failedNext, .endOfFeed:
                    feed
                }
            }
            .navigationTitle(String(localized: "episodes.title"))
        }
        .task {
            viewModel.loadFirstPage()
        }
    }

    private var feed: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.itemViewStates) { item in
                    EpisodeRow(episode: item)
                        .onAppear {
                            viewModel.itemDidAppear(item)
                        }
                }

                footer
            }
            .padding()
        }
        .accessibilityIdentifier("episode-list")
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
        case .loadingFirst, .loaded, .refreshing, .failedFirst, .endOfFeed:
            EmptyView()
        }
    }
}
