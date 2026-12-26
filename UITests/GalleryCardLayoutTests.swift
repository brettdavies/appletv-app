import XCTest

@MainActor
final class GalleryCardLayoutTests: XCTestCase, Polling {
  private static let safeTop: CGFloat = 59.5
  private static let safeBottom: CGFloat = 1020.5
  private static let focusLift: CGFloat = 14

  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var hero: XCUIElement { app.descendants(matching: .any)["galleryHero"] }
  private var watchLive: XCUIElement { app.buttons["watchLive"] }
  private var firstCard: XCUIElement { app.buttons["launchTogether"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func still(_ number: Int) -> XCUIElement { app.buttons["sample-\(number)"] }

  func testTheLargestTextShowsFourStillsOnOneLineAndTheWholeCardOnDownAndTheTitleBackOnUp() async throws {
    try await openTheGallery(app, scenario: "nothing-live", extra: ["-AATTextSize", "largest"])
    XCTAssertLessThanOrEqual(still(5).frame.maxX, 1840.5, "the fourth still is cut off")
    XCTAssertGreaterThanOrEqual(still(6).frame.minX, 1839.5, "a fifth still is across the row")
    XCTAssertLessThanOrEqual(still(3).frame.maxY, Self.safeBottom, "the row is below the safe area")
    assertTheTopLineIsOneLineAtTheMargins(in: app, at: "the largest text")
    let heroBefore = hero.frame
    XCTAssertGreaterThanOrEqual(heroBefore.minY, Self.safeTop, "the title starts above the safe area")
    XCTAssertLessThanOrEqual(firstCard.frame.minY, 1050, "nothing shows that there are cards: \(firstCard.frame)")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.firstCard.hasFocus }, upTo: 5), "Down did not reach the card")
    XCTAssertTrue(
      wait(until: { self.firstCard.frame.maxY <= Self.safeBottom + Self.focusLift }, upTo: 5),
      "the card is not inside the safe area: \(firstCard.frame)"
    )
    XCTAssertGreaterThanOrEqual(firstCard.frame.minY, Self.safeTop - Self.focusLift, "the card starts above the safe area")
    XCTAssertGreaterThan(firstCard.frame.height, 400, "the card did not grow: \(firstCard.frame)")

    XCUIRemote.shared.press(.up)
    XCTAssertTrue(wait(until: { self.still(1).hasFocus }, upTo: 5), "Up did not reach the first still")
    XCTAssertTrue(
      wait(until: { abs(self.hero.frame.minY - heroBefore.minY) < 2 && abs(self.hero.frame.height - heroBefore.height) < 2 }, upTo: 5),
      "the title did not come back: \(hero.frame) against \(heroBefore)"
    )
  }

  func testLongTitlesLeaveNothingOverlappingAndEverythingInsideTheSafeAreaAtNormalAndLargestText() async throws {
    try await reachTheGalleryWithLongTitles(extra: [])
    assertLayout(at: "normal text", titleTallerThan: 330, including: "allVideos")
    try await DevServer.control(["golive": "sample-4"])
    XCTAssertTrue(wait(until: { self.watchLive.label == "Watch Live, 2 broadcasts" }, upTo: 30), "the line did not count two")
    assertLayout(at: "normal text with two live", titleTallerThan: 330, including: "allVideos")
    app.terminate()

    try await reachTheGalleryWithLongTitles(extra: ["-AATTextSize", "largest"])
    assertLayout(at: "the largest text", titleTallerThan: 300)
  }

  private func reachTheGalleryWithLongTitles(extra: [String]) async throws {
    try await DevServer.control(["scenario": "long-titles"])
    app.launchArguments = ["-AATReset", "YES"] + extra
    app.launch()
    XCTAssertTrue(app.otherElements["playerPosition"].appears(within: 20), "the live video did not open")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not reach the Gallery")
    XCTAssertTrue(watchLive.appears(within: 10), "the live button is missing")
  }

  private func assertLayout(at setting: String, titleTallerThan minimum: CGFloat, including extra: String...) {
    let parts = ["watchLive", "gallerySearch", "settingsButton", "galleryHero", "sample-3"] + extra
    let frames = parts.map { ($0, app.descendants(matching: .any)[$0].frame) }
    for (name, frame) in frames {
      XCTAssertFalse(frame.isEmpty, "\(name) has no frame at \(setting)")
      XCTAssertGreaterThanOrEqual(frame.minY, Self.safeTop, "\(name) is above the safe area at \(setting)")
      XCTAssertLessThanOrEqual(frame.maxY, Self.safeBottom, "\(name) is below the safe area at \(setting)")
      if name != "sample-3" {
        XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(name) is left of the safe area at \(setting)")
        XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(name) is right of the safe area at \(setting)")
      }
    }
    for (index, first) in frames.enumerated() {
      for second in frames[(index + 1)...] {
        XCTAssertFalse(first.1.intersects(second.1), "\(first.0) \(first.1) overlaps \(second.0) \(second.1) at \(setting)")
      }
    }
    XCTAssertGreaterThan(hero.frame.height, minimum, "the title is cut short at \(setting)")
  }
}
