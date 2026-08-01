import Foundation

enum APIError: Error, Sendable {
    case transport(URLError)
    case unacceptableStatus(Int)
    case decoding(DecodingError)
}
