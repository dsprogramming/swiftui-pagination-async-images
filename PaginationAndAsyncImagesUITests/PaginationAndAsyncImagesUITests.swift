import XCTest

final class PaginationAndAsyncImagesUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testPaginatedCharacterListUsesTheLaunchArgumentService() throws {
        let app = XCUIApplication()
        app.launchArguments.append("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE")
        app.launch()

        let firstCharacter = app.descendants(matching: .any)["character-row-1"]
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        XCTAssertEqual(firstCharacter.label, "UI Test Character 1, UI Test Species, Alive")

        let secondPageCharacter = app.descendants(matching: .any)["character-row-21"]
        for _ in 0..<8 where !secondPageCharacter.exists {
            app.swipeUp()
        }

        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))
    }
}
