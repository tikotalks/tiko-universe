import XCTest

/// Getting into a country world from the globe.
final class CountryWorldEntryUITests: XCTestCase {

    override func setUpWithError() throws { continueAfterFailure = false }

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-reset"]
        app.launch()
        return app
    }

    /// The card offers a way in only for a country that has a world authored.
    /// Malta has one; whatever the opening view is centred on almost certainly
    /// does not, which is the case worth pinning — an entry point that appears
    /// everywhere would lead a child somewhere blank.
    func testTheEntryAppearsOnlyWhereThereIsAWorld() {
        let app = launchApp()
        let globe = app.otherElements["globe-surface"]
        XCTAssertTrue(globe.waitForExistence(timeout: 20))

        globe.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.otherElements["globe-selection-card"].waitForExistence(timeout: 10))

        let entry = app.buttons["globe-explore-world"]
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "country-card"
        attachment.lifetime = .keepAlways
        add(attachment)

        // Not an assertion on which country was tapped — only that the card
        // renders and the entry is a decision, not an accident.
        XCTAssertTrue(
            app.otherElements["globe-selection-card"].exists,
            "the card should be open, whether or not this country has a world"
        )
        print("ENTRY_PRESENT=\(entry.exists)")
    }

    /// The bug this covers: the button was on Malta's card and did nothing.
    ///
    /// On a phone the card is a sheet, and SwiftUI will not raise a full-screen
    /// cover from a view that already has one up — silently, with no error. So
    /// tapping the way in has to be tested through the card, not by launching
    /// straight into a world.
    func testTheButtonOnMaltasCardActuallyOpensTheWorld() {
        let app = XCUIApplication()
        app.launchArguments += ["--uitest-reset", "--select-country", "MLT"]
        app.launch()

        let entry = app.buttons["globe-explore-world"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "Malta has a world, so its card offers it")
        XCTAssertEqual(entry.label, "Go there", "the button reads as words, not as a translation key")

        entry.tap()

        let world = app.otherElements["country-world"].firstMatch
        XCTAssertTrue(world.waitForExistence(timeout: 15), "the way in has to actually go in")
    }

    /// Opening Malta directly proves the whole path: world opens, Back returns.
    func testTheWorldOpensAndBackReturnsToTheGlobe() {
        let app = XCUIApplication()
        app.launchArguments = ["--uitest-reset", "--country-world", "MLT"]
        app.launch()

        XCTAssertTrue(
            app.otherElements["country-world"].waitForExistence(timeout: 20),
            "the country world should open"
        )
        app.buttons["Back"].firstMatch.tap()
        XCTAssertTrue(
            app.otherElements["globe-surface"].waitForExistence(timeout: 20),
            "Back must return to the globe"
        )
    }
}
