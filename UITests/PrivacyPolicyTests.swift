import XCTest

@MainActor
final class PrivacyPolicyTests: XCTestCase {
  private let app = XCUIApplication()
  private var screens: LaunchScreens { LaunchScreens(app: app) }
  private var row: XCUIElement { app.buttons["privacyPolicyRow"] }
  private var help: XCUIElement { app.buttons["helpRow"] }
  private var shelf: XCUIElement { screens.any("topShelfStyle") }
  private var text: XCUIElement { screens.any("privacyPolicyText") }

  override func setUp() async throws {
    continueAfterFailure = false
  }

  private struct Reading {
    let offset: Double
    let viewport: Double
    let content: Double

    var isAtEnd: Bool { offset >= content - viewport - 1 }
  }

  /// The debug probe's "offset viewport content", in points.
  private func scroll() -> Reading? {
    guard let value = screens.any("privacyPolicyScroll").value as? String else { return nil }
    let numbers = value.split(separator: " ").compactMap { Double($0) }
    return numbers.count == 3 ? Reading(offset: numbers[0], viewport: numbers[1], content: numbers[2]) : nil
  }

  private func offset() -> Double { scroll()?.offset ?? 0 }

  private func openThePolicy() async throws {
    try await screens.openSettings()
    _ = screens.eventually(upTo: 1) { false }
    for (name, element) in [("Top Shelf", shelf), ("Help", help), ("Privacy Policy", row)] {
      XCUIRemote.shared.press(.down)
      XCTAssertTrue(screens.eventually(upTo: 5) { element.hasFocus }, "Down did not reach \(name)")
    }
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(text.appears(within: 10), "the policy did not open")
    XCTAssertTrue(screens.eventually(upTo: 5) { scroll() != nil }, "the scroll probe has no reading")
    _ = screens.eventually(upTo: 1) { false }
  }

  func testThePolicyScrollsByPagesToTheEndAndBackReturnsToTheRow() async throws {
    try await openThePolicy()
    let start = try XCTUnwrap(scroll())
    XCTAssertGreaterThan(start.content, start.viewport * 2, "the policy is not longer than two screens")

    XCUIRemote.shared.press(.up)
    _ = screens.eventually(upTo: 1) { false }
    XCTAssertEqual(offset(), 0, "Up at the top moved the text")

    XCUIRemote.shared.press(.down)
    XCTAssertTrue(
      screens.eventually(upTo: 5) { offset() > start.viewport / 2 },
      "one Down did not move the text by more than half a screen: \(String(describing: scroll()))"
    )
    _ = screens.eventually(upTo: 1) { false }
    XCTAssertLessThan(offset(), start.viewport, "one Down moved the text by a whole screen or more")

    var presses = 1
    while scroll()?.isAtEnd == false, presses < 12 {
      let before = offset()
      XCUIRemote.shared.press(.down)
      presses += 1
      XCTAssertTrue(screens.eventually(upTo: 5) { offset() > before }, "Down \(presses) did not move the text")
    }
    XCTAssertTrue(scroll()?.isAtEnd == true, "the end was not reached in \(presses) presses: \(String(describing: scroll()))")
    XCTAssertLessThan(presses, 12)
    XCTAssertTrue(
      screens.eventually(upTo: 5) { scroll().map { $0.offset >= $0.content - $0.viewport } ?? false },
      "the last step did not finish: \(String(describing: scroll()))"
    )

    let end = offset()
    XCUIRemote.shared.press(.down)
    _ = screens.eventually(upTo: 1) { false }
    XCTAssertEqual(offset(), end, "Down at the end moved the text")

    XCUIRemote.shared.press(.up, forDuration: 2)
    XCTAssertTrue(screens.eventually(upTo: 5) { offset() == 0 }, "holding Up did not carry the text to the top")

    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(screens.eventually(upTo: 5) { !text.exists }, "Back left the text on screen")
    XCTAssertTrue(screens.eventually(upTo: 5) { row.hasFocus }, "Back did not return to the row")
  }
}
