import Foundation

/// A URL normalised for shared image-cache and in-flight-download lookup.
struct CacheKey: Hashable, Sendable {
    private let normalisedURL: String

    init(_ url: URL) {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            normalisedURL = url.absoluteString
            return
        }

        let scheme = components.scheme?.lowercased()
        let host = components.host?.lowercased()
        let sortedQueryItems = components.queryItems?
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.name == rhs.element.name {
                    return lhs.offset < rhs.offset
                }

                return lhs.element.name < rhs.element.name
            }
            .map(\.element)

        components.scheme = scheme
        components.host = host
        components.fragment = nil

        if let scheme,
           (scheme == "https" && components.port == 443) ||
               (scheme == "http" && components.port == 80) {
            components.port = nil
        }

        components.queryItems = sortedQueryItems
        normalisedURL = components.url?.absoluteString ?? components.string ?? url.absoluteString
    }
}
