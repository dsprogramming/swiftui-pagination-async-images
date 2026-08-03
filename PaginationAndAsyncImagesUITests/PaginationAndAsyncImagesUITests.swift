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

        let firstCharacter = app.buttons["character-row-1"]
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        XCTAssertEqual(firstCharacter.label, "UI Test Character 1, UI Test Species, Alive")

        let secondPageCharacter = app.buttons["character-row-21"]
        for _ in 0..<8 where !secondPageCharacter.exists {
            app.swipeUp()
        }

        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))
    }

    @MainActor
    func testSwitchingTabsPreservesTheLoadedCharacterPages() throws {
        let app = XCUIApplication()
        app.launchArguments.append("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE")
        app.launch()

        let secondPageCharacter = app.buttons["character-row-21"]
        for _ in 0..<8 where !secondPageCharacter.exists {
            app.swipeUp()
        }
        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))

        let episodesTab = app.tabBars.buttons["episodes-tab"]
        XCTAssertTrue(episodesTab.waitForExistence(timeout: 5))
        episodesTab.tap()
        XCTAssertTrue(app.navigationBars["Episodes"].waitForExistence(timeout: 5))

        let charactersTab = app.tabBars.buttons["characters-tab"]
        charactersTab.tap()

        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))
    }
}
