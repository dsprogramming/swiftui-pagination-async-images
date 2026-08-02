import Foundation

enum APIError: Error, Sendable {
    case transport(URLError)
    case unacceptableStatus(Int)
    case decoding(DecodingError)

    var userFacingMessage: String {
        switch self {
        case let .transport(error) where error.code == .notConnectedToInternet:
            String(localized: "api-error.offline")
        case .transport:
            String(localized: "api-error.transport")
        case .unacceptableStatus, .decoding:
            String(localized: "api-error.generic")
        }
    }
}
