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

        let firstCharacter = app.buttons["character-list-item-1"]
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        XCTAssertEqual(firstCharacter.label, "UI Test Character 1, UI Test Species, Alive")

        let secondPageCharacter = app.buttons["character-list-item-21"]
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

        let secondPageCharacter = app.buttons["character-list-item-21"]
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

    @MainActor
    func testSwitchingToGridPreservesTheLoadedCharacterPages() throws {
        let app = XCUIApplication()
        app.launchArguments.append("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE")
        app.launch()

        let secondPageCharacter = app.buttons["character-list-item-21"]
        for _ in 0..<8 where !secondPageCharacter.exists {
            app.swipeUp()
        }
        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))

        let layoutMenu = app.buttons["character-layout-menu"]
        XCTAssertTrue(layoutMenu.waitForExistence(timeout: 5))
        layoutMenu.tap()
        app.buttons["Grid"].tap()

        XCTAssertTrue(app.scrollViews["character-grid"].waitForExistence(timeout: 5))
        for _ in 0..<8 where !secondPageCharacter.exists {
            app.swipeUp()
        }
        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))
    }

    @MainActor
    func testSelectingAStatusFilterReloadsTheOfflineCharacterFeed() throws {
        let app = XCUIApplication()
        app.launchArguments.append("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE")
        app.launch()

        let filterMenu = app.buttons["character-status-filter-menu"]
        XCTAssertTrue(filterMenu.waitForExistence(timeout: 5))
        filterMenu.tap()
        app.buttons["Dead"].tap()

        let firstCharacter = app.buttons["character-list-item-1"]
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        XCTAssertEqual(firstCharacter.label, "UI Test Character 1, UI Test Species, Dead")
    }

    @MainActor
    func testPushingCharacterDetailHidesTheTabBar() throws {
        let app = XCUIApplication()
        app.launchArguments.append("USE_LAUNCH_ARGUMENT_CHARACTER_SERVICE")
        app.launch()

        let firstCharacter = app.buttons["character-list-item-1"]
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        firstCharacter.tap()

        XCTAssertTrue(app.navigationBars["UI Test Character 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)

        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        backButton.tap()

        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
    }
}
