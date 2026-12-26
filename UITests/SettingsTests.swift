import XCTest

@MainActor
final class SettingsTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var terms: XCUIElement { screens.any("spaceflightTerms") }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var helpRow: XCUIElement { app.buttons["helpRow"] }
  private var policyRow: XCUIElement { app.buttons["privacyPolicyRow"] }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private func press(_ button: XCUIRemote.Button) { XCUIRemote.shared.press(button) }

  private func assertFocus(_ element: XCUIElement, _ message: String) {
    XCTAssertTrue(screens.eventually(upTo: 5) { element.hasFocus }, message)
  }

  private func backToTheGallery() {
    press(.menu)
    XCTAssertTrue(screens.gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(screens.eventually(upTo: 5) { screens.settingsButton.hasFocus }, "focus is not on the Settings button")
  }

  func testEveryRowTakesFocusChangesWhatItNamesAndIsKeptAfterARelaunch() async throws {
    try await screens.openSettings()
    assertTheRowsStartAsTheyShould()
    walkTheRowsAndSwitchTwo()
    openHelpAndComeBack()
    assertTheChoicesAreKeptAfterARelaunch()
  }

  private func assertTheRowsStartAsTheyShould() {
    XCTAssertEqual(app.staticTexts["Settings"].frame.minX, 80, accuracy: 1, "the title is not at the left margin")
    XCTAssertTrue(app.staticTexts["How the app looks at the top of the Home Screen."].exists, "Top Shelf has no help line")
    XCTAssertEqual(terms.value as? String, "off", "Spaceflight Terms does not start off")
    XCTAssertEqual(shelf.value as? String, "Cards", "the Top Shelf row does not start on Cards")
    for name in ["settingsStatement", "settingsMaker"] {
      let line = app.staticTexts[name]
      XCTAssertGreaterThanOrEqual(line.frame.minX, 79.5, "\(name) is left of the safe area")
      XCTAssertLessThanOrEqual(line.frame.maxY, 1030, "\(name) runs off the screen")
      XCTAssertFalse(line.hasFocus, "\(name) took focus")
    }
  }

  private func walkTheRowsAndSwitchTwo() {
    press(.up)
    XCTAssertTrue(terms.hasFocus, "focus left the first row for something else")
    press(.select)
    XCTAssertEqual(terms.value as? String, "on", "Select did not turn Spaceflight Terms on")
    press(.down)
    assertFocus(shelf, "Down did not reach the Top Shelf row")
    press(.select)
    XCTAssertEqual(shelf.value as? String, "Full Screen", "Select did not step the Top Shelf row")
    XCTAssertEqual(terms.value as? String, "on", "the Top Shelf row changed Spaceflight Terms")
    press(.down)
    assertFocus(helpRow, "Down did not reach the Help row")
    press(.down)
    assertFocus(policyRow, "Down did not reach the Privacy Policy row")
    press(.down)
    XCTAssertTrue(policyRow.hasFocus, "focus left the last row for something else")
    _ = screens.eventually(upTo: 1) { false }
    for (name, element) in [("Help", helpRow), ("Top Shelf", shelf), ("Spaceflight Terms", terms)] {
      press(.up)
      assertFocus(element, "Up did not return to \(name)")
    }
  }

  private func openHelpAndComeBack() {
    for element in [shelf, helpRow] {
      press(.down)
      assertFocus(element, "Down did not reach \(element)")
    }
    press(.select)
    let page = screens.any("helpPage")
    XCTAssertTrue(page.appears(within: 5), "Help did not open")
    for line in page.staticTexts.allElementsBoundByIndex {
      XCTAssertLessThanOrEqual(line.frame.maxY, 1020.5, "\(line.label) runs off the screen")
    }
    press(.menu)
    assertFocus(helpRow, "Back did not return to the Help row")
    backToTheGallery()
  }

  private func assertTheChoicesAreKeptAfterARelaunch() {
    app.terminate()
    app.launchArguments = []
    app.launch()
    XCTAssertTrue(screens.gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(screens.moveFocusAcrossTheTopBand(to: screens.settingsButton), "focus did not reach the gear")
    press(.select)
    XCTAssertTrue(screens.settings.appears(within: 10), "Settings did not open")
    XCTAssertEqual(terms.value as? String, "on", "Spaceflight Terms was not kept")
    XCTAssertEqual(shelf.value as? String, "Full Screen", "the Top Shelf row was not kept")
    assertFocus(terms, "Settings did not start on Spaceflight Terms")
    press(.down)
    assertFocus(shelf, "Down did not reach the Top Shelf row")
    press(.select)
    XCTAssertEqual(shelf.value as? String, "Cards", "Select did not step the Top Shelf row back to Cards")
  }
}
