import Foundation

enum ImageLoadError: Error, Sendable {
    case invalidResponse
    case unacceptableStatus(Int)
    case undecodable
}
