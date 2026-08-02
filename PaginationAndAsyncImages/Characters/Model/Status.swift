import Foundation

enum Status: String, Hashable, Sendable {
    case alive
    case dead
    case unknown

    /// Maps API values case-insensitively and deliberately absorbs unsupported values.
    /// A new upstream status must not make one record prevent its entire page from decoding.
    init(apiValue: String) {
        switch apiValue.lowercased() {
        case Self.alive.rawValue:
            self = .alive
        case Self.dead.rawValue:
            self = .dead
        default:
            self = .unknown
        }
    }
}
