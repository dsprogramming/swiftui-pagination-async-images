import Foundation
import OSLog

nonisolated struct APIClient: Sendable {
    private static let logger = Logger(
        subsystem: "com.dsprogramming.paginationandasyncimages",
        category: "networking"
    )

    private let baseURL: URL
    private let session: URLSession
    private let cancellationCheckpoint: @Sendable () throws -> Void

    init(
        baseURL: URL,
        session: URLSession = .shared,
        cancellationCheckpoint: @escaping @Sendable () throws -> Void = {
            try Task.checkCancellation()
        }
    ) {
        self.baseURL = baseURL
        self.session = session
        self.cancellationCheckpoint = cancellationCheckpoint
    }

    /// Sends a request through the HTTP pipeline. The cancellation checkpoint is after the
    /// download and before decoding so abandoned work does not spend time decoding JSON.
    func send<Response: Decodable & Sendable>(
        endpoint: Endpoint,
        as responseType: Response.Type
    ) async throws -> Response {
        guard let url = endpoint.url(relativeTo: baseURL) else {
            throw APIError.transport(URLError(.badURL))
        }

        let request = URLRequest(url: url)
        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled && Task.isCancelled {
            throw CancellationError()
        } catch let error as URLError {
            throw APIError.transport(error)
        } catch {
            throw APIError.transport(
                URLError(
                    .unknown,
                    userInfo: [NSUnderlyingErrorKey: error]
                )
            )
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.transport(URLError(.badServerResponse))
        }

        guard (200..<300).contains(httpResponse.statusCode) else {
            throw APIError.unacceptableStatus(httpResponse.statusCode)
        }

        try cancellationCheckpoint()

        do {
            return try JSONDecoder().decode(responseType, from: data)
        } catch let error as DecodingError {
            Self.logger.error("Failed to decode API response.")
            throw APIError.decoding(error)
        } catch {
            Self.logger.error("Failed to decode API response.")
            throw APIError.decoding(
                .dataCorrupted(
                    .init(
                        codingPath: [],
                        debugDescription: "The response could not be decoded.",
                        underlyingError: error
                    )
                )
            )
        }
    }
}
