import XCTest

final class PaginationAndAsyncImagesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAppLaunches() throws {
        let app = XCUIApplication()
        app.launchArguments.append("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE")
        app.launch()

        XCTAssertEqual(app.state, .runningForeground)
    }
}
