import XCTest

final class PaginationAndAsyncImagesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppShowsTitleOnLaunch() throws {
        let app = XCUIApplication()
        app.launch()

        let title = app.staticTexts["appTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        XCTAssertEqual(title.label, "Pagination & Async Images")
    }
}
