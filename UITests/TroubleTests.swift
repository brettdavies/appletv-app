import XCTest

@MainActor
final class TroubleTests: XCTestCase {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var tryAgain: XCUIElement { app.buttons["tryAgain"] }
  private var showAll: XCUIElement { app.buttons["showAll"] }
  private var settingsButton: XCUIElement { app.buttons["settingsButton"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func assertCentered(_ elements: [XCUIElement], _ what: String) {
    let frames = elements.map(\.frame)
    let block = frames.dropFirst().reduce(frames[0]) { $0.union($1) }
    XCTAssertEqual(block.midX, 960, accuracy: 3, "\(what) is not centered across: \(block)")
    XCTAssertEqual(block.midY, 540, accuracy: 3, "\(what) is not centered down: \(block)")
  }

  private func assertInsideTheSafeArea(_ elements: [XCUIElement], _ what: String) {
    for frame in elements.map(\.frame) {
      XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(what) leaves the safe area: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(what) leaves the safe area: \(frame)")
      XCTAssertGreaterThanOrEqual(frame.minY, 59.5, "\(what) leaves the safe area: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxY, 1020.5, "\(what) leaves the safe area: \(frame)")
    }
  }

  func testOfflineWithSavedStillsDimsThemAndOnlyTryAgainTakesFocus() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launch()
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 20))
    app.terminate()
    app.launchArguments = ["-AATOffline", "YES"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(
      app.staticTexts["Videos will be ready to play when this Apple TV is back online."].exists, "wrong words"
    )
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    let title = app.staticTexts["No Connection"].frame
    XCTAssertEqual(title.minX, 80, accuracy: 1, "the message over saved stills is not at the left")
    let words = app.staticTexts["Videos will be ready to play when this Apple TV is back online."].frame
    XCTAssertTrue(
      title.minY < words.minY && words.minY < tryAgain.frame.minY, "the message is not read before its button"
    )
    XCTAssertEqual(tryAgain.label, "Try Again")
    XCTAssertFalse(app.buttons["sample-1"].exists, "a dimmed still is reachable")
    XCTAssertFalse(settingsButton.exists, "a top button shows while offline")
    for press in [XCUIRemote.Button.down, .right, .left, .up] {
      XCUIRemote.shared.press(press)
      XCTAssertTrue(tryAgain.hasFocus, "focus left Try Again on \(press)")
    }
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(tryAgain.exists, "Try Again went away while still offline")
  }

  func testOfflineWithNothingSavedShowsTheMessageAloneCenteredInsideTheSafeAreaAtTheLargestText() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    app.launchArguments += ["-AATOffline", "YES", "-AATTextSize", "largest"]
    app.launch()

    XCTAssertTrue(app.staticTexts["No Connection"].appears(within: 15), "no message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    XCTAssertFalse(gallery.exists)
    assertCentered(noConnectionBlock(), "No Connection")
    assertInsideTheSafeArea(noConnectionBlock(), "No Connection")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.activityIndicators.firstMatch.appears(within: 2), "Try Again showed no progress")
    XCTAssertTrue(tryAgain.hasFocus, "focus left Try Again while it was busy")
    let spinner = app.activityIndicators.firstMatch.frame
    XCTAssertGreaterThan(spinner.minY, tryAgain.frame.maxY, "the progress is drawn on the button: \(spinner)")
    let outcome = app.staticTexts["Checked again. Still offline."]
    XCTAssertTrue(outcome.appears(within: 5), "nothing says the try failed")
    XCTAssertFalse(app.activityIndicators.firstMatch.exists, "the progress never ended")
    XCTAssertTrue(tryAgain.hasFocus, "focus left Try Again after it failed")
    XCTAssertEqual(outcome.frame.midX, tryAgain.frame.midX, accuracy: 3, "the outcome is not under the button")
    assertInsideTheSafeArea([outcome], "the outcome")
  }

  func testAnEmptyLibraryOffersTryAgainWhichHasFocusAndSaysWhenItIsStillEmpty() async throws {
    try await DevServer.control(["scenario": "empty"])
    app.launch()

    let title = app.staticTexts["No Videos Yet"]
    XCTAssertTrue(title.appears(within: 15), "no message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    assertCentered([title, tryAgain], "the empty library's message")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.staticTexts["Checked again. Still empty."].appears(within: 10), "nothing says the try found nothing")
  }

  func testAChoiceThatHidesEverythingSaysSoInOneSentenceAndShowAllBringsTheStillsBack() async throws {
    try await DevServer.control(["scenario": "past-launch"])
    app.launchArguments += ["-showsBroadcasts", "<false/>", "-showsVideos", "<true/>"]
    app.launch()

    XCTAssertTrue(app.staticTexts["Nothing to Show"].appears(within: 10), "no title")
    XCTAssertEqual(app.staticTexts["Nothing to Show"].frame.minX, 80, accuracy: 1, "the title is not at the left")
    XCTAssertTrue(app.staticTexts["Broadcasts are off in All Videos."].exists, "no sentence")
    XCTAssertTrue(eventually(5) { self.showAll.exists })
    if !showAll.hasFocus { XCUIRemote.shared.press(.down) }
    XCTAssertTrue(eventually(5) { self.showAll.hasFocus }, "focus did not reach Show All")
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(app.buttons["sample-1"].appears(within: 5), "the stills did not return")
    XCTAssertFalse(app.staticTexts["Nothing to Show"].exists)
  }

  func testServerTroubleShowsTheMessageAndTryAgainBringsTheListBackOnceTheServerReturns() async throws {
    try await DevServer.control(["scenario": "nothing-live"])
    try await DevServer.control(["down": "on"])
    app.launch()
    XCTAssertTrue(app.staticTexts["Videos aren't available right now."].appears(within: 20), "no message")
    XCTAssertTrue(eventually(5) { self.tryAgain.hasFocus }, "Try Again has no focus")
    assertCentered([app.staticTexts["Videos aren't available right now."], tryAgain], "the server message")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.staticTexts["Checked again. Still unavailable."].appears(within: 10), "nothing says the try failed")

    try await DevServer.control(["down": "off"])
    XCUIRemote.shared.press(.select)

    XCTAssertTrue(gallery.appears(within: 10), "Try Again did not bring the list back")
    XCTAssertTrue(app.buttons["sample-1"].exists)
  }

  private func noConnectionBlock() -> [XCUIElement] {
    [
      app.staticTexts["No Connection"], app.staticTexts["Videos will appear when this Apple TV is back online."],
      tryAgain,
    ]
  }
}
