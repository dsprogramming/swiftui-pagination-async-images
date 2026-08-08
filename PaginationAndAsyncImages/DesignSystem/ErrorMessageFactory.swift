import Foundation

enum ErrorMessageFactory {
    static func message(for error: APIError) -> String {
        switch error {
        case let .transport(error) where error.code == .notConnectedToInternet:
            String(localized: "api-error.offline")
        case .transport:
            String(localized: "api-error.transport")
        case .unacceptableStatus, .decoding:
            String(localized: "api-error.generic")
        }
    }
}
