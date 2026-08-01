import Testing
@testable import PaginationAndAsyncImages

@Suite("Status")
struct StatusTests {
    @Test(
        "API values are matched without regard to letter casing",
        arguments: [
            StatusCase(apiValue: "Alive", expected: .alive),
            StatusCase(apiValue: "alive", expected: .alive),
            StatusCase(apiValue: "ALIVE", expected: .alive),
            StatusCase(apiValue: "Dead", expected: .dead),
            StatusCase(apiValue: "dEaD", expected: .dead),
            StatusCase(apiValue: "unknown", expected: .unknown),
            StatusCase(apiValue: "UNKNOWN", expected: .unknown)
        ]
    )
    func apiValuesAreCaseInsensitive(_ testCase: StatusCase) {
        #expect(Status(apiValue: testCase.apiValue) == testCase.expected)
    }

    @Test("unsupported API values map to unknown without throwing")
    func unsupportedAPIValueMapsToUnknown() {
        #expect(Status(apiValue: "Pending") == .unknown)
    }

    struct StatusCase: Sendable {
        let apiValue: String
        let expected: Status
    }
}
