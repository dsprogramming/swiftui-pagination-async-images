import SwiftUI
import UIKit
import OSLog

@MainActor
struct RemoteImage: View {
    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "images"
    )

    let url: URL

    @Environment(\.imageLoader) private var loader
    @State private var phase: Phase = .loading

    private enum Phase: Equatable {
        case loading
        case loaded(UIImage, animated: Bool)
        case failed
    }

    var body: some View {
        content
            .animation(.easeIn(duration: 0.2), value: phase)
            .task(id: url) {
                await load()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            placeholder
        case let .loaded(image, animated):
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .transition(animated ? .opacity : .identity)
        case .failed:
            placeholder
                .overlay {
                    Image(systemName: "photo.badge.exclamationmark")
                        .foregroundStyle(.secondary)
                }
        }
    }

    private var placeholder: some View {
        Rectangle()
            .fill(.quaternary)
    }

    private func load() async {
        if let cachedImage = loader.cachedImage(for: url) {
            phase = .loaded(cachedImage, animated: false)
            return
        }

        phase = .loading
        do {
            let image = try await loader.image(for: url)
            phase = .loaded(image, animated: true)
        } catch is CancellationError {
            // Disappearance and row reuse are lifecycle events, not visible failures.
        } catch {
            Self.logger.error(
                "Image loading failed for \(url.absoluteString, privacy: .public): \(String(describing: error), privacy: .public)"
            )
            phase = .failed
        }
    }
}
