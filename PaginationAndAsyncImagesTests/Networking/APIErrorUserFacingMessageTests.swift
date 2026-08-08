import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("ErrorMessageFactory")
struct ErrorMessageFactoryTests {
    @Test("an offline transport error has dedicated recovery copy")
    func offlineTransportErrorHasDedicatedRecoveryCopy() {
        let error = APIError.transport(URLError(.notConnectedToInternet))

        #expect(ErrorMessageFactory.message(for: error) == "No internet connection.")
    }

    @Test("other transport errors use the server-reachability copy")
    func otherTransportErrorsUseServerReachabilityCopy() {
        let error = APIError.transport(URLError(.timedOut))

        #expect(ErrorMessageFactory.message(for: error) == "Couldn't reach the server.")
    }

    @Test(arguments: [
        APIError.unacceptableStatus(500),
        APIError.decoding(
            .dataCorrupted(
                .init(codingPath: [], debugDescription: "Malformed response")
            )
        )
    ])
    func nonTransportErrorsUseGenericCopy(error: APIError) {
        #expect(ErrorMessageFactory.message(for: error) == "Something went wrong.")
    }
}
