import Foundation

nonisolated struct Endpoint: Sendable {
    let path: String
    let queryItems: [URLQueryItem]

    init(path: String, queryItems: [URLQueryItem] = []) {
        self.path = path
        self.queryItems = queryItems
    }

    func url(relativeTo baseURL: URL) -> URL? {
        let endpointURL = baseURL.appending(path: path, directoryHint: .notDirectory)
        var components = URLComponents(
            url: endpointURL,
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = queryItems
        return components?.url
    }
}
