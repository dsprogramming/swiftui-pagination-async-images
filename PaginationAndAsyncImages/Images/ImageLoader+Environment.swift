import SwiftUI

private let defaultImageLoader = ImageLoader()

extension EnvironmentValues {
    @Entry var imageLoader = defaultImageLoader
}
