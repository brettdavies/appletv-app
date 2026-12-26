import XCTest

@MainActor
final class LandTogetherPageTests: LaunchTogetherUITestCase {
  private var card: XCUIElement { app.buttons["landTogether"] }

  private func word(_ menu: String) -> String { element(menu).value as? String ?? "" }
  private func isFocused(_ id: String) -> Bool { element(id).hasFocusInside }

  private func choice(_ words: String) -> XCUIElement {
    app.cells.containing(NSPredicate(format: "label == %@", words)).firstMatch
  }

  private func focusKindMenu() {
    XCUIRemote.shared.press(.up)
    for _ in 0 ..< 4 where !wait(until: { self.isFocused("menu-kind") }, upTo: 1.5) { XCUIRemote.shared.press(.left) }
    XCTAssertTrue(wait(until: { self.isFocused("menu-kind") }, upTo: 5), "Up did not reach the kind menu")
  }

  private func chooseKind(_ words: String) {
    focusKindMenu()
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(choice(words).appears(within: 5), "\(words) is not on offer")
    for _ in 0 ..< 4 where !choice(words).hasFocus { XCUIRemote.shared.press(.down) }
    for _ in 0 ..< 4 where !choice(words).hasFocus { XCUIRemote.shared.press(.up) }
    XCTAssertTrue(choice(words).hasFocus, "\(words) did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(choice(words).vanishes(within: 5), "the menu did not close")
    XCTAssertTrue(wait(until: { self.isFocused("menu-kind") }, upTo: 5), "focus left the kind menu")
  }

  private func chooseFirst(_ number: Int) {
    for index in 0 ..< number {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(wait(until: { self.chosenCount == index + 1 }, upTo: 5), "choice \(index + 1) did not show")
      if index < number - 1 { XCUIRemote.shared.press(.right) }
    }
  }

  private func backToTheStills() {
    XCUIRemote.shared.press(.down)
    XCTAssertTrue(wait(until: { self.stills.contains { $0.hasFocus } }, upTo: 5), "Down did not return to the stills")
  }

  func testChoicesFollowTheKindStartOpensThePicturesAndBackReturnsTwiceToTheCard() async throws {
    app.launchArguments += ["-AATVoiceOver", "YES"]
    try await openTogetherPage(scenario: "landings", card: "landTogether")
    chooseFirst(3)
    XCTAssertTrue(wait(until: { self.chosenRows.count == 3 }, upTo: 5), "\(chosenRows)")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3", "chosen-sample-5"], "the list does not hold the three chosen")

    chooseKind("Ship Landings")

    XCTAssertGreaterThan(element("launchCount").frame.minY, 0, "the page did not stay at the top")
    XCTAssertTrue(wait(until: { self.chosenRows.count == 2 }, upTo: 5), "the Falcon 9 stayed: \(chosenRows)")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3"], "the list does not hold the two chosen")
    XCTAssertTrue(still("sample-1").label.hasSuffix("chosen, 1 of 4"), still("sample-1").label)
    XCTAssertTrue(still("sample-3").label.hasSuffix("chosen, 2 of 4"), still("sample-3").label)
    backToTheStills()
    focusStart()
    XCUIRemote.shared.press(.select)

    waitForTheClocks(pictures: 2)
    XCTAssertTrue(wait(until: { self.sharedClockSays.hasPrefix("Landing in") }, upTo: 30), "the clock says \(sharedClockSays)")
    XCTAssertEqual(sharedClock.label, "Landing clock", "the shared clock has another name")
    waitForTheClocksToMeet(pictures: 2)
    XCTAssertTrue(clocks.values.allSatisfy { $0 < 0 }, "the pictures are not before their landings: \(clocks)")

    XCUIRemote.shared.press(.menu)
    if !page.appears(within: 3) { XCUIRemote.shared.press(.menu) }
    XCTAssertTrue(page.appears(within: 10), "Back did not return to the page")
    XCTAssertTrue(wait(until: { self.start.hasFocus }, upTo: 10), "focus did not return to Start")
    XCTAssertEqual(chosenRows, ["chosen-sample-1", "chosen-sample-3"], "the choices were lost")
    XCTAssertEqual(word("menu-kind"), "Ship Landings", "the kind was lost")
    XCUIRemote.shared.press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(wait(until: { self.card.hasFocus }, upTo: 10), "focus did not return to the Land Together card")
  }

  func testAtTheLargestTextTheMenusStayLeftOfTheListTwoStillsFitAcrossAndTheListKeepsItsHeight() async throws {
    app.launchArguments += ["-AATTextSize", "largest"]
    try await openTogetherPage(scenario: "landings", card: "landTogether")
    for id in ["menu-kind", "menu-rocket", "menu-site", "menu-year"] {
      let frame = element(id).frame
      XCTAssertGreaterThanOrEqual(frame.minX, 0, "\(id) runs off the left edge: \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, 1450, "\(id) reaches the list: \(frame)")
    }
    for move in [XCUIRemote.Button.down, .up] {
      XCUIRemote.shared.press(move)
      app.waitForFocus()
    }
    let ids = stills.prefix(4).map(\.identifier)
    XCTAssertEqual(ids.count, 4, "the page lists fewer than four launches: \(ids)")
    let second = still(ids[1]), third = still(ids[2]), fourth = still(ids[3])
    XCTAssertEqual(fourth.frame.minX - third.frame.minX, 450, accuracy: 2, "the stills are not two across")
    XCTAssertGreaterThan(third.frame.minY, second.frame.minY + 100, "a third still is on the first row")
    XCTAssertGreaterThanOrEqual(start.frame.minY, 0, "Start is above the top of the screen")
    XCTAssertLessThanOrEqual(start.frame.maxY, 1080, "Start is off the screen")

    let height = start.frame.minY
    for (index, move) in [XCUIRemote.Button.right, .down, .left, .up].enumerated() {
      XCUIRemote.shared.press(.select)
      XCTAssertTrue(wait(until: { self.chosenCount == index + 1 }, upTo: 5), "choice \(index + 1) did not show")
      XCTAssertEqual(start.frame.minY, height, accuracy: 2, "Start moved with \(index + 1) chosen")
      XCUIRemote.shared.press(move)
      app.waitForFocus()
    }
  }

  private func still(_ id: String) -> XCUIElement { app.buttons[id] }
}
