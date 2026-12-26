import XCTest

@MainActor
final class GalleryTopLineTests: XCTestCase, Polling {
  private let app = XCUIApplication()
  private var nextLaunch: XCUIElement { app.buttons["nextLaunchButton"] }
  private var watchLive: XCUIElement { app.buttons["watchLive"] }
  private var multiview: XCUIElement { app.buttons["galleryMultiview"] }
  private var settings: XCUIElement { app.buttons["settingsButton"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func line(first: XCUIElement) -> [CGRect] {
    [first, multiview, settings].map(\.frame)
  }

  private func settle() { _ = wait(until: { false }, upTo: 1) }

  private func assertSame(_ now: [CGRect], as before: [CGRect], _ message: String) {
    XCTAssertEqual(now.count, before.count, message)
    for (a, b) in zip(now, before) {
      XCTAssertEqual(a.minX, b.minX, accuracy: 1, message)
      XCTAssertEqual(a.minY, b.minY, accuracy: 1, message)
      XCTAssertEqual(a.width, b.width, accuracy: 1, message)
      XCTAssertEqual(a.height, b.height, accuracy: 1, message)
    }
  }

  private func move(_ button: XCUIRemote.Button, to target: XCUIElement) {
    settle()
    XCUIRemote.shared.press(button)
    XCTAssertTrue(wait(until: { target.exists && target.hasFocus }, upTo: 5), "\(button) did not reach \(target)")
  }

  func testTheFirstButtonsWordsFollowWhatIsLiveUnderFocusAndNothingMoves() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    XCTAssertFalse(app.buttons["sample-6"].exists, "a posted video is in a new install's row")
    move(.up, to: nextLaunch)
    settle()
    let before = line(first: nextLaunch)

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "the words did not change under focus")
    XCTAssertEqual(watchLive.label, "Watch Live, Sample Flight 2")
    XCTAssertTrue(watchLive.hasFocus, "focus moved when something went live")
    assertSame(line(first: watchLive), as: before, "a button moved when something went live")

    move(.right, to: multiview)
    settle()
    let beforeTheEnd = line(first: watchLive)
    try await DevServer.control(["end": "sample-2"])
    XCTAssertTrue(nextLaunch.appears(within: 30), "Watch Live stayed after the broadcast ended")
    XCTAssertTrue(multiview.hasFocus, "focus moved when the broadcast ended")
    assertSame(line(first: nextLaunch), as: beforeTheEnd, "a button moved when the broadcast ended")

    move(.down, to: app.buttons["sample-1"])
    try await assertGoingLiveWhileAStillHasFocusKeepsFocusOnIt()
    move(.up, to: watchLive)
    settle()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 15), "Select did not open the broadcast")
  }

  func testMultiviewLeavesWithTwoLiveOnlyOnceFocusHasLeftItAndComesBack() async throws {
    try await openTheGallery(app, scenario: "nothing-live")
    move(.up, to: nextLaunch)
    move(.right, to: multiview)
    try await DevServer.control(["golive": "sample-2"])
    try await DevServer.control(["golive": "sample-3"])
    XCTAssertTrue(wait(until: { self.watchLive.exists && self.watchLive.label == "Watch Live, 2 broadcasts" }, upTo: 30))
    XCTAssertTrue(multiview.hasFocus, "Multiview left with focus on it")

    move(.left, to: watchLive)
    XCTAssertTrue(wait(until: { !self.multiview.exists }, upTo: 5), "Multiview stayed beside a button that does the same")
    XCTAssertTrue(watchLive.hasFocus, "focus was lost when Multiview left")

    try await DevServer.control(["end": "sample-3"])
    XCTAssertTrue(multiview.appears(within: 30), "Multiview did not come back")
    XCTAssertTrue(watchLive.hasFocus, "focus was lost when Multiview came back")
  }

  private func assertGoingLiveWhileAStillHasFocusKeepsFocusOnIt() async throws {
    let still = app.buttons["sample-1"]
    XCTAssertTrue(wait(until: { still.hasFocus }, upTo: 5), "Down did not return to the first still")
    settle()
    let minX = still.frame.minX

    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(watchLive.appears(within: 30), "the first button did not change when a broadcast went live")
    XCTAssertTrue(still.hasFocus, "focus left the still when a broadcast went live")
    XCTAssertEqual(still.frame.minX, minX, accuracy: 1, "the focused still moved when a broadcast went live")
  }
}
