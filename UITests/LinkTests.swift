import XCTest

@MainActor
final class LinkTests: XCTestCase {
  private let app = XCUIApplication()
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var countdown: XCUIElement { app.descendants(matching: .any)["countdown"] }
  private var position: XCUIElement { app.otherElements["playerPosition"] }
  private var readout: XCUIElement { app.otherElements["multiviewState"] }
  private var togetherReadout: XCUIElement { app.otherElements["togetherState"] }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES"]
  }

  private func launch(scenario: String) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launch()
  }

  private func open(_ link: String) {
    app.open(URL(string: "adastratv://\(link)")!)
  }

  private func field(_ name: String) -> String? {
    (readout.value as? String)?.split(separator: " ").first { $0.hasPrefix(name) }.map { String($0.dropFirst(name.count)) }
  }

  private var tileIDs: [String] {
    field("tiles=")?.split(separator: ",").compactMap { $0.split(separator: ":").first.map(String.init) } ?? []
  }

  private var clocks: [Double] {
    let value = (togetherReadout.value as? String) ?? ""
    guard let list = value.split(separator: " ").first(where: { $0.hasPrefix("clocks=") })?.dropFirst("clocks=".count)
    else { return [] }
    return list.split(separator: ",").compactMap { $0.split(separator: ":").last.flatMap { Double($0) } }
  }

  private func openGallery(scenario: String = "nothing-live") async throws {
    try await launch(scenario: scenario)
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    XCTAssertTrue(app.buttons["sample-1"].appears(within: 10), "the first still did not appear")
    XCTAssertTrue(eventually(5) { app.buttons["sample-1"].hasFocus }, "the first still has no focus")
  }

  func testPlayWithSeveralLiveOpensTheSplitWithThatOneHeard() async throws {
    try await launch(scenario: "two-live")
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
    XCTAssertTrue(eventually(10) { field("sound=") == "sample-3" }, "the newest did not have the sound")
    open("play/sample-1")
    XCTAssertTrue(eventually(10) { field("sound=") == "sample-1" }, "the link did not choose the sound")
    XCTAssertEqual(Set(tileIDs), ["sample-1", "sample-3"])
  }

  func testLinksMoveFocusToAVideoPlayItAndOpenTheCountdownAndTheHiddenVideoPage() async throws {
    try await openGallery()
    open("video/sample-4")
    XCTAssertTrue(eventually(10) { app.buttons["sample-4"].hasFocus }, "focus did not reach the video")
    XCTAssertFalse(position.exists, "the link started the video")

    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { app.buttons["sample-5"].hasFocus }, "Right did not move focus")
    open("video/sample-4")
    XCTAssertTrue(eventually(10) { app.buttons["sample-4"].hasFocus }, "the same link did not move focus again while shown")

    XCUIRemote.shared.press(.right)
    XCTAssertTrue(eventually(5) { app.buttons["sample-5"].hasFocus }, "Right did not move focus")
    XCUIRemote.shared.press(.home)
    open("video/sample-4")
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not come back")
    XCTAssertTrue(eventually(10) { app.buttons["sample-4"].hasFocus }, "the same link did not move focus after leaving")

    XCUIRemote.shared.press(.select)
    XCTAssertTrue(position.appears(within: 15), "Select did not play the video")
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back did not return to the Gallery")
    XCTAssertTrue(eventually(5) { app.buttons["sample-4"].hasFocus }, "focus did not return to the video")

    open("countdown/launch-2")
    XCTAssertTrue(countdown.appears(within: 10), "the countdown did not open")
    XCTAssertTrue(app.buttons["goToGallery"].appears(within: 5))
    app.waitForFocus()
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(eventually(5) { app.buttons["nextLaunchButton"].hasFocus }, "focus is not on the button")

    XCTAssertFalse(app.buttons["sample-6"].exists, "the posted video is in the row")
    open("video/sample-6")
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")
    XCTAssertTrue(eventually(10) { app.buttons["sample-1"].hasFocus }, "focus is not on the first picture")
    XCTAssertFalse(app.buttons["sample-6"].exists, "the page shows the hidden video")
    let count = app.descendants(matching: .any)["launchCount"]
    XCTAssertTrue(count.exists, "the page has no count line")
    XCTAssertTrue(count.label.hasSuffix("broadcasts"), count.label)
  }

  func testAVideoBeyondTheRowOpensAllVideosOnItAndBackReachesTheYearMenuThenTheGallery() async throws {
    try await openGallery(scenario: "years")
    XCTAssertFalse(app.buttons["sample-30"].exists, "the video is in the row")
    open("video/sample-30")
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")
    XCTAssertTrue(eventually(10) { app.buttons["sample-30"].hasFocus }, "focus did not reach the video")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(
      eventually(10) { app.descendants(matching: .any)["menu-year"].hasFocusInside }, "Back did not reach the Year menu"
    )
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
  }

  func testTheTogetherLinkOpensTheTwoVideosLinedUpAndBackReturnsToThePageThenTheGallery() async throws {
    try await launch(scenario: "past-launch")
    XCTAssertTrue(gallery.appears(within: 15), "the Gallery did not appear")
    open("together/sample-1/sample-3")
    XCTAssertTrue(readout.appears(within: 20), "the split did not open")
    XCTAssertTrue(eventually(10) { Set(tileIDs) == ["sample-1", "sample-3"] }, "the two videos did not open: \(tileIDs)")
    XCTAssertTrue(
      eventually(40) { clocks.count == 2 && abs(clocks[0] - clocks[1]) < 0.5 },
      "the two clocks did not line up: \(clocks)"
    )
    let page = app.descendants(matching: .any)["togetherScreen"]
    XCTAssertTrue(eventually(20) { field("controls=") == "closed" }, "the first-time controls stayed open")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(page.appears(within: 10), "Back did not return to the page")
    for id in ["sample-1", "sample-3"] {
      XCTAssertTrue(eventually(5) { app.descendants(matching: .any)["chosen-\(id)"].exists }, "\(id) is not chosen on the page")
    }
    pressBackUntilTheGallery(in: app)
    XCTAssertTrue(gallery.exists, "Back from the page did not return to the Gallery")
  }
}
