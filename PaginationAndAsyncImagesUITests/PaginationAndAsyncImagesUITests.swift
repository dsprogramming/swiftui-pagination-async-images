import XCTest

final class PaginationAndAsyncImagesUITests: XCTestCase {
    private enum Identifier {
        static let characterList = "character-list"
        static let characterGrid = "character-grid"
        static let characterLayoutMenu = "character-layout-menu"
        static let characterStatusFilterMenu = "character-status-filter-menu"
        static let charactersTab = "characters-tab"
        static let episodeList = "episode-list"
        static let episodesTab = "episodes-tab"

        static func character(_ id: Int) -> String {
            "character-list-item-\(id)"
        }

        static func episode(_ id: Int) -> String {
            "episode-list-item-\(id)"
        }

        static func listFavorite(_ id: Int) -> String {
            "character-favorite-list-\(id)"
        }

        static func gridFavorite(_ id: Int) -> String {
            "character-favorite-grid-\(id)"
        }

        static func detailFavorite(_ id: Int) -> String {
            "character-favorite-detail-\(id)"
        }
    }

    private enum Appearance {
        case standard
        case dark
        case accessibilityExtraExtraExtraLarge
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCharacterListPaginatesOfflineAndExposesActivatableRows() {
        let app = launchApp()

        let firstCharacter = character(1, in: app)
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        XCTAssertTrue(firstCharacter.isHittable)
        XCTAssertEqual(firstCharacter.label, characterLabel(id: 1, status: "Alive"))

        let secondPageCharacter = scrollToCharacter(21, in: app)
        XCTAssertEqual(secondPageCharacter.label, characterLabel(id: 21, status: "Alive"))
    }

    @MainActor
    func testSwitchingCharacterLayoutsPreservesPaginatedContentAndAccessibility() {
        let app = launchApp()
        let secondPageCharacter = scrollToCharacter(21, in: app)

        selectGridLayout(in: app)

        let grid = app.scrollViews[Identifier.characterGrid]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        for _ in 0..<8 where !secondPageCharacter.isHittable {
            grid.swipeUp()
        }
        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))
        XCTAssertTrue(secondPageCharacter.isHittable)
        XCTAssertEqual(secondPageCharacter.label, characterLabel(id: 21, status: "Alive"))
    }

    @MainActor
    func testGridLayoutIsRestoredAfterAnOfflineRelaunchWithoutRestoringTransientState() {
        let app = launchApp()
        let secondPageCharacter = scrollToCharacter(21, in: app)

        selectGridLayout(in: app)
        let grid = app.scrollViews[Identifier.characterGrid]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        for _ in 0..<8 where !secondPageCharacter.isHittable {
            grid.swipeUp()
        }
        XCTAssertTrue(secondPageCharacter.isHittable)
        secondPageCharacter.tap()
        XCTAssertTrue(app.navigationBars["UI Test Character 21"].waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = [
            "USE_LAUNCH_ARGUMENT_FIXTURE_SERVICES",
            "-character-favorites.ids",
            "invalid"
        ]
        app.launch()

        XCTAssertTrue(app.scrollViews[Identifier.characterGrid].waitForExistence(timeout: 5))
        XCTAssertFalse(app.collectionViews[Identifier.characterList].exists)
        XCTAssertTrue(app.navigationBars["Characters"].waitForExistence(timeout: 5))
        XCTAssertTrue(character(1, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(character(21, in: app).exists)
    }

    @MainActor
    func testStatusFilterReloadsTheOfflineCharacterFeed() {
        let app = launchApp()

        let filterMenu = app.buttons[Identifier.characterStatusFilterMenu]
        XCTAssertTrue(filterMenu.waitForExistence(timeout: 5))
        filterMenu.tap()
        app.buttons["Dead"].tap()

        let firstCharacter = character(1, in: app)
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        XCTAssertEqual(firstCharacter.label, characterLabel(id: 1, status: "Dead"))
    }

    @MainActor
    func testNameSearchComposesWithStatusClearsOfflineAndShowsUsefulNoResultsCopy() {
        let app = launchApp()

        let filterMenu = app.buttons[Identifier.characterStatusFilterMenu]
        XCTAssertTrue(filterMenu.waitForExistence(timeout: 5))
        filterMenu.tap()
        app.buttons["Dead"].tap()
        XCTAssertTrue(character(1, in: app).waitForExistence(timeout: 5))

        let searchField = app.searchFields["Search characters"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText("21")

        let searchResult = character(21, in: app)
        XCTAssertTrue(searchResult.waitForExistence(timeout: 8))
        XCTAssertEqual(searchResult.label, characterLabel(id: 21, status: "Dead"))

        let clearButton = searchField.buttons["Clear text"]
        XCTAssertTrue(clearButton.waitForExistence(timeout: 5))
        clearButton.tap()

        let restoredFilteredCharacter = character(1, in: app)
        XCTAssertTrue(restoredFilteredCharacter.waitForExistence(timeout: 8))
        XCTAssertEqual(
            restoredFilteredCharacter.label,
            characterLabel(id: 1, status: "Dead")
        )

        searchField.tap()
        searchField.typeText("No match")

        XCTAssertTrue(app.staticTexts["No characters found"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Try a different name or status."].exists)
    }

    @MainActor
    func testSwitchingTabsPreservesIndependentPaginatedFeeds() {
        let app = launchApp()
        let secondPageCharacter = scrollToCharacter(21, in: app)

        selectEpisodesTab(in: app)
        XCTAssertFalse(secondPageCharacter.exists)
        let secondPageEpisode = scrollToEpisode(21, in: app)

        selectCharactersTab(in: app)
        XCTAssertTrue(secondPageCharacter.waitForExistence(timeout: 5))
        XCTAssertFalse(secondPageEpisode.exists)

        selectEpisodesTab(in: app)
        XCTAssertTrue(secondPageEpisode.waitForExistence(timeout: 5))
    }

    @MainActor
    func testEpisodeListPaginatesOfflineWithCombinedAccessibility() {
        let app = launchApp()
        selectEpisodesTab(in: app)

        let firstEpisode = episode(1, in: app)
        XCTAssertTrue(firstEpisode.waitForExistence(timeout: 5))
        XCTAssertEqual(firstEpisode.label, episodeLabel(id: 1))

        let secondPageEpisode = scrollToEpisode(21, in: app)
        XCTAssertEqual(secondPageEpisode.label, episodeLabel(id: 21))
    }

    @MainActor
    func testCharacterDetailHidesAndRestoresTheTabBar() {
        let app = launchApp()

        let firstCharacter = character(1, in: app)
        XCTAssertTrue(firstCharacter.waitForExistence(timeout: 5))
        firstCharacter.tap()

        XCTAssertTrue(app.navigationBars["UI Test Character 1"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.firstMatch.exists)

        let backButton = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(backButton.waitForExistence(timeout: 5))
        backButton.tap()

        XCTAssertTrue(app.tabBars.buttons[Identifier.charactersTab].waitForExistence(timeout: 5))
    }

    @MainActor
    func testFavoriteControlsStayLocalAndShareAccessibleStateAcrossEveryPresentation() {
        let app = launchApp()
        let listFavorite = app.buttons[Identifier.listFavorite(1)]

        assertFavorite(listFavorite, isSelected: false)
        listFavorite.tap()
        assertFavorite(listFavorite, isSelected: true)
        XCTAssertTrue(app.navigationBars["Characters"].exists)
        XCTAssertFalse(app.navigationBars["UI Test Character 1"].exists)

        selectGridLayout(in: app)
        let gridFavorite = app.buttons[Identifier.gridFavorite(1)]
        assertFavorite(gridFavorite, isSelected: true)
        gridFavorite.tap()
        assertFavorite(gridFavorite, isSelected: false)
        XCTAssertTrue(app.navigationBars["Characters"].exists)
        XCTAssertFalse(app.navigationBars["UI Test Character 1"].exists)

        gridFavorite.tap()
        assertFavorite(gridFavorite, isSelected: true)
        character(1, in: app).tap()

        XCTAssertTrue(app.navigationBars["UI Test Character 1"].waitForExistence(timeout: 5))
        let detailFavorite = app.buttons[Identifier.detailFavorite(1)]
        assertFavorite(detailFavorite, isSelected: true)
        detailFavorite.tap()
        assertFavorite(detailFavorite, isSelected: false)
        XCTAssertTrue(app.navigationBars["UI Test Character 1"].exists)

        detailFavorite.tap()
        assertFavorite(detailFavorite, isSelected: true)
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.scrollViews[Identifier.characterGrid].waitForExistence(timeout: 5))
        assertFavorite(app.buttons[Identifier.gridFavorite(1)], isSelected: true)
        selectListLayout(in: app)
        assertFavorite(app.buttons[Identifier.listFavorite(1)], isSelected: true)
    }

    @MainActor
    func testFavoriteRestoresAfterAnOfflineRelaunchWithoutRestoringFeedOrNavigation() {
        let app = launchApp()
        let listFavorite = app.buttons[Identifier.listFavorite(1)]
        assertFavorite(listFavorite, isSelected: false)

        listFavorite.tap()
        assertFavorite(listFavorite, isSelected: true)

        app.terminate()
        app.launchArguments = [
            "USE_LAUNCH_ARGUMENT_FIXTURE_SERVICES",
            "-character-list.selected-layout",
            "list"
        ]
        app.launch()

        XCTAssertTrue(app.navigationBars["Characters"].waitForExistence(timeout: 5))
        XCTAssertTrue(character(1, in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(character(21, in: app).exists)
        assertFavorite(app.buttons[Identifier.listFavorite(1)], isSelected: true)
    }

    @MainActor
    func testAccessibilityDynamicTypeSupportsBothTabsAndCharacterLayouts() {
        let app = launchApp(appearance: .accessibilityExtraExtraExtraLarge)

        verifyEveryPresentation(in: app)
    }

    @MainActor
    func testDarkModeSupportsBothTabsAndCharacterLayouts() {
        let app = launchApp(appearance: .dark)

        verifyEveryPresentation(in: app)
    }

    @MainActor
    private func launchApp(appearance: Appearance = .standard) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "USE_LAUNCH_ARGUMENT_FIXTURE_SERVICES",
            "-character-list.selected-layout",
            "list",
            "-character-favorites.ids",
            "invalid"
        ]

        switch appearance {
        case .standard:
            break
        case .dark:
            app.launchArguments += [
                "-AppleInterfaceStyle",
                "Dark",
                "-AppleInterfaceStyleSwitchesAutomatically",
                "0"
            ]
        case .accessibilityExtraExtraExtraLarge:
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName",
                "UICTContentSizeCategoryAccessibilityXXXL"
            ]
        }

        app.launch()
        return app
    }

    @MainActor
    private func character(_ id: Int, in app: XCUIApplication) -> XCUIElement {
        app.buttons[Identifier.character(id)]
    }

    @MainActor
    private func episode(_ id: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[Identifier.episode(id)]
    }

    @MainActor
    private func scrollToCharacter(_ id: Int, in app: XCUIApplication) -> XCUIElement {
        let element = character(id, in: app)
        let list = app.collectionViews[Identifier.characterList]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for _ in 0..<8 where !element.exists {
            list.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        return element
    }

    @MainActor
    private func scrollToEpisode(_ id: Int, in app: XCUIApplication) -> XCUIElement {
        let element = episode(id, in: app)
        let list = app.scrollViews[Identifier.episodeList]
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for _ in 0..<8 where !element.exists {
            list.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        return element
    }

    @MainActor
    private func selectGridLayout(in app: XCUIApplication) {
        let layoutMenu = app.buttons[Identifier.characterLayoutMenu]
        XCTAssertTrue(layoutMenu.waitForExistence(timeout: 5))
        layoutMenu.tap()
        app.buttons["Grid"].tap()
    }

    @MainActor
    private func selectListLayout(in app: XCUIApplication) {
        let layoutMenu = app.buttons[Identifier.characterLayoutMenu]
        XCTAssertTrue(layoutMenu.waitForExistence(timeout: 5))
        layoutMenu.tap()
        app.buttons["List"].tap()
    }

    @MainActor
    private func assertFavorite(_ button: XCUIElement, isSelected: Bool) {
        XCTAssertTrue(button.waitForExistence(timeout: 5))

        let expectedLabel = isSelected ? "Remove from favorites" : "Add to favorites"
        let expectedValue = isSelected ? "Filled star" : "Empty star"
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { element, _ in
                guard let button = element as? XCUIElement else {
                    return false
                }
                return button.label == expectedLabel
                    && button.isSelected == isSelected
                    && (button.value as? String) == expectedValue
            },
            object: button
        )

        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    @MainActor
    private func selectEpisodesTab(in app: XCUIApplication) {
        let episodesTab = app.tabBars.buttons[Identifier.episodesTab]
        XCTAssertTrue(episodesTab.waitForExistence(timeout: 5))
        XCTAssertEqual(episodesTab.label, "Episodes")
        episodesTab.tap()
        XCTAssertTrue(app.navigationBars["Episodes"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func selectCharactersTab(in app: XCUIApplication) {
        let charactersTab = app.tabBars.buttons[Identifier.charactersTab]
        XCTAssertTrue(charactersTab.waitForExistence(timeout: 5))
        XCTAssertEqual(charactersTab.label, "Characters")
        charactersTab.tap()
        XCTAssertTrue(app.navigationBars["Characters"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func verifyEveryPresentation(in app: XCUIApplication) {
        let charactersTab = app.tabBars.buttons[Identifier.charactersTab]
        let episodesTab = app.tabBars.buttons[Identifier.episodesTab]
        XCTAssertTrue(charactersTab.waitForExistence(timeout: 5))
        XCTAssertTrue(episodesTab.waitForExistence(timeout: 5))
        XCTAssertTrue(charactersTab.isSelected)

        let firstListCharacter = character(1, in: app)
        XCTAssertTrue(firstListCharacter.waitForExistence(timeout: 5))
        XCTAssertTrue(firstListCharacter.isHittable)
        XCTAssertEqual(firstListCharacter.label, characterLabel(id: 1, status: "Alive"))

        selectGridLayout(in: app)
        let firstGridCharacter = character(1, in: app)
        let secondGridCharacter = character(2, in: app)
        XCTAssertTrue(firstGridCharacter.waitForExistence(timeout: 5))
        XCTAssertTrue(secondGridCharacter.waitForExistence(timeout: 5))
        XCTAssertTrue(firstGridCharacter.isHittable)
        XCTAssertEqual(firstGridCharacter.label, characterLabel(id: 1, status: "Alive"))
        XCTAssertLessThan(firstGridCharacter.frame.minX, secondGridCharacter.frame.minX)
        XCTAssertEqual(firstGridCharacter.frame.minY, secondGridCharacter.frame.minY, accuracy: 1)

        selectEpisodesTab(in: app)
        XCTAssertTrue(episodesTab.isSelected)
        let firstEpisode = episode(1, in: app)
        XCTAssertTrue(firstEpisode.waitForExistence(timeout: 5))
        XCTAssertTrue(firstEpisode.isHittable)
        XCTAssertEqual(firstEpisode.label, episodeLabel(id: 1))
    }

    private func characterLabel(id: Int, status: String) -> String {
        "UI Test Character \(id), UI Test Species, \(status)"
    }

    private func episodeLabel(id: Int) -> String {
        "Episode: \(episodeCode(id: id)), UI Test Episode \(id), December 2, 2013"
    }

    private func episodeCode(id: Int) -> String {
        "S01E" + String(format: "%02d", id)
    }
}
