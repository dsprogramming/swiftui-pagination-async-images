import Foundation
import Testing
@testable import PaginationAndAsyncImages

@Suite("APIError user-facing messages")
struct APIErrorUserFacingMessageTests {
    @Test("an offline transport error has dedicated recovery copy")
    func offlineTransportErrorHasDedicatedRecoveryCopy() {
        let error = APIError.transport(URLError(.notConnectedToInternet))

        #expect(error.userFacingMessage == "No internet connection.")
    }

    @Test("other transport errors use the server-reachability copy")
    func otherTransportErrorsUseServerReachabilityCopy() {
        let error = APIError.transport(URLError(.timedOut))

        #expect(error.userFacingMessage == "Couldn't reach the server.")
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
        #expect(error.userFacingMessage == "Something went wrong.")
    }
}
