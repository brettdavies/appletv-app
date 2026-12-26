import XCTest

@MainActor
final class LandTogetherTests: LaunchTogetherUITestCase {
  func testTwoPicturesStartAMinuteBeforeTheControlsReadInOrderAndFourPicturesStayTogether() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await openTogetherPage(scenario: "landings", card: "landTogether")
    XCUIRemote.shared.press(.playPause)
    waitForTheClocks(pictures: 2)
    XCTAssertTrue(wait { everyClock(isBetween: -61, and: -45) }, "they did not start a minute before: \(clocks)")
    XCTAssertEqual(sharedClock.label, "Landing clock", "the shared clock has another name")
    XCTAssertTrue(sharedClockSays.hasPrefix("Landing in"), "the clock says \(sharedClockSays)")
    try await theControlsReadInOrder()
    try await fourPicturesStayTogether()
    try await nextMomentAndTheOtherMode()
  }

  private func theControlsReadInOrder() async throws {
    openTheControls()
    let labels = [
      "control-launchTogether": "Launch Together", "control-landing": "Go to Landing",
      "control-nextMoment": "Next Moment", "control-remove": "Remove",
    ]
    for (id, label) in labels {
      XCTAssertTrue(wait { element(id).exists }, "\(id) is missing")
      XCTAssertEqual(element(id).label, label, "\(id) has another label")
    }
    XCTAssertFalse(element("control-liftoff").exists, "Liftoff stayed while landing is on")
    XCTAssertFalse(element("control-landTogether").exists, "Land Together is offered while it is on")
    let order = ["control-launchTogether", "control-landing", "control-nextMoment", "control-remove"]
    let positions = order.map { element($0).frame.minX }
    XCTAssertEqual(positions, positions.sorted(), "the buttons are not in order from the left: \(positions)")
    XCTAssertTrue(sharedClock.exists, "the clock left with the controls open")
    XCTAssertTrue(wait(upTo: 30) { element("add-sample-5").exists && element("add-sample-6").exists }, "the row lacks the landings")
    XCTAssertFalse(element("add-sample-4").exists, "the row offers a launch with no booster landing")
    closeTheControls()
  }

  private func fourPicturesStayTogether() async throws {
    add("sample-5", making: 3)
    add("sample-6", making: 4)
    let spread = largestSpread(over: 4, pictures: 4)
    XCTAssertGreaterThan(spread.reads, 3, "the clocks were not read")
    XCTAssertLessThan(spread.gap, 0.5, "the four clocks drifted apart")
  }

  private func nextMomentAndTheOtherMode() async throws {
    openTheControls()
    press("control-landing")
    XCTAssertTrue(wait { !controlsAreOpen }, "Landing left the controls open")
    XCTAssertTrue(wait(upTo: 30) { everyClock(isBetween: -61, and: -45) }, "Landing did not restart every picture a minute before: \(clocks)")
    nextMoment(reaching: -10)
    press("control-launchTogether")
    XCTAssertTrue(wait(upTo: 30) { everyClock(isBetween: -31, and: -15) }, "Launch Together did not line the pictures up again: \(clocks)")
    openTheControls()
    XCTAssertTrue(wait { element("add-sample-4").exists }, "the row lacks the launch with no landing")
  }
}
