import XCTest

@MainActor
final class AddVideoEmptyTests: MultiviewUITestCase {
  func testWithOnlyPostedVideosLeftToAddTheAddVideoRowSaysTheyAreOff() async throws {
    try await DevServer.control(["scenario": "extras"])
    app.launch()
    XCTAssertTrue(gallery.waitForExistence(timeout: 15), "no list")
    XCTAssertTrue(app.buttons["sample-3"].appears(within: 10), "the only broadcast did not appear")
    XCUIRemote.shared.press(.up)
    moveFocus(to: "galleryMultiview", pressing: .right, upTo: 4)
    XCTAssertTrue(element("galleryMultiview").hasFocus, "focus did not reach the Multiview button")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(readout.waitForExistence(timeout: 20), "the split did not open")

    let empty = element("addVideoEmpty")
    XCTAssertTrue(wait { controlsAreOpen }, "the controls did not open")
    XCTAssertTrue(empty.waitForExistence(timeout: 5), "the row has no words")
    XCTAssertEqual(empty.label, "Posted videos are off in All Videos.", "the row says something else")
    XCTAssertFalse(empty.hasFocus, "the words took focus")
    XCTAssertTrue(wait { focusIsInTheControls }, "focus did not go to the buttons")
  }
}
