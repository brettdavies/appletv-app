import XCTest

@MainActor
final class FindLaunchTests: XCTestCase {
  private let app = XCUIApplication()
  private let calendar = Calendar.current
  private var allVideos: XCUIElement { app.descendants(matching: .any)["allVideosScreen"] }
  private var gallery: XCUIElement { app.descendants(matching: .any)["gallery"] }
  private func item(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id] }
  private func still(_ id: String) -> XCUIElement { app.buttons[id] }
  private func word(_ menu: String) -> String { item(menu).value as? String ?? "" }

  private func isFocused(_ id: String) -> Bool { item(id).hasFocusInside }
  private var count: String { item("launchCount").label }

  override func setUp() async throws {
    continueAfterFailure = false
    app.launchArguments = ["-AATReset", "YES", "-AATShowsVideos", "YES"]
  }

  private func openAllVideos(scenario: String = "years", extra: [String] = []) async throws {
    try await DevServer.control(["scenario": scenario])
    app.launchArguments += extra
    app.launch()
    XCTAssertTrue(still("sample-1").appears(within: 20), "the first still did not appear")
    XCTAssertTrue(app.focusAllVideosCard(), "the All Videos card did not get focus")
    XCUIRemote.shared.press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open")
    XCTAssertTrue(eventually(5) { self.still("sample-1").hasFocus }, "the first still has no focus")
  }

  private func press(_ button: XCUIRemote.Button, times: Int = 1) {
    for _ in 0 ..< times { XCUIRemote.shared.press(button) }
  }

  private func focusMenu(_ id: String) {
    _ = eventually(1) { false }
    press(.up)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Up did not reach All Rockets")
    press(.right, times: ["menu-rocket", "menu-site", "menu-year", "menu-videos"].firstIndex(of: id) ?? 0)
    XCTAssertTrue(eventually(5) { self.isFocused(id) }, "\(id) did not get focus")
  }

  private var focusedLabel: String {
    app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch.label
  }

  private func isOnScreen(_ element: XCUIElement) -> Bool {
    element.exists && element.frame.minY >= 0 && element.frame.maxY <= 1080
  }

  private func choice(_ words: String) -> XCUIElement {
    app.cells.containing(NSPredicate(format: "label == %@", words)).firstMatch
  }

  private func choose(_ words: String, in menu: String) {
    XCTAssertTrue(isFocused(menu), "\(menu) has no focus")
    press(.select)
    XCTAssertTrue(choice(words).appears(within: 5), "\(words) is not on offer in \(menu)")
    _ = eventually(1) { false }
    for _ in 0 ..< 24 where !choice(words).hasFocus { press(.down) }
    for _ in 0 ..< 24 where !choice(words).hasFocus { press(.up) }
    XCTAssertTrue(choice(words).hasFocus, "\(words) did not get focus; focus is on \(focusedLabel)")
    press(.select)
    XCTAssertTrue(choice(words).vanishes(within: 5), "the menu did not close")
    XCTAssertTrue(eventually(5) { self.isFocused(menu) }, "focus left \(menu)")
  }

  private struct Item {
    let id: String
    let date: Date
    let kind: String
    let rocket: String?
  }

  private func listing() async throws -> [Item] {
    try await DevServer.control(["scenario": "years"])
    let manifest = try await DevServer.manifest()
    let launches = try XCTUnwrap(manifest["launches"] as? [[String: Any]])
    let rockets = Dictionary(uniqueKeysWithValues: launches.compactMap { launch in
      (launch["id"] as? String).flatMap { id in (launch["rocket"] as? String).map { (id, $0) } }
    })
    let formatter = ISO8601DateFormatter()
    return try XCTUnwrap(manifest["videos"] as? [[String: Any]]).compactMap { video in
      guard let id = video["id"] as? String, let text = video["date"] as? String, let date = formatter.date(from: text),
            let kind = video["kind"] as? String, video["state"] as? String != "upcoming"
      else { return nil }
      let rocket = (video["launchId"] as? String).flatMap { rockets[$0] }
      return Item(id: id, date: date, kind: kind, rocket: rocket)
    }
  }

  private func headings() -> [String] {
    app.staticTexts.allElementsBoundByIndex.map(\.label)
  }

  private var yearTwoBack: Int { calendar.component(.year, from: Date()) - 2 }

  private func newest(in year: Int, of items: [Item]) -> [Item] {
    items.filter { calendar.component(.year, from: $0.date) == year }.sorted { $0.date > $1.date }
  }

  func testTheWholePageFromOpeningItThroughItsMenusAndBackToTheGallery() async throws {
    let items = try await listing()
    let now = Date()
    let yearStart = try XCTUnwrap(calendar.dateInterval(of: .year, for: now)).start
    let ninety = try XCTUnwrap(calendar.date(byAdding: .day, value: -90, to: now))
    let recent = items.filter { $0.date >= min(yearStart, calendar.startOfDay(for: ninety)) }.count
    let year = yearTwoBack
    let inYear = newest(in: year, of: items)
    try await openAllVideos()

    assertThePageAsItOpens(recent: recent)
    assertUpReachesTheMenusAndDownReturns()
    assertBackFromFarDownReachesTheYearMenuAtTheTop()
    try assertAYearNarrowsThePageAndAllYearsBringsEverythingBack(year: year, inYear: inYear, total: items.count)
    assertStarshipNarrowsItsLaunchesAndBackClosesTheSiteMenu(launches: items.filter { $0.rocket == "starship" && $0.kind == "broadcast" }.count)
    assertBackReachesTheGalleryAndTheNextVisitStartsWide()
  }

  private func assertThePageAsItOpens(recent: Int) {
    XCTAssertEqual(word("menu-year"), "Recent", "the year menu is not on Recent")
    XCTAssertEqual(word("menu-rocket"), "All Rockets", "the rocket menu is not on All Rockets")
    XCTAssertEqual(word("menu-site"), "All Landing Sites", "the site menu is not on All Landing Sites")
    XCTAssertEqual(count, "\(recent) recent videos", "the count is not the recent videos")
    XCTAssertTrue(still("sample-1").hasFocus, "the first still has no focus")
    XCTAssertEqual(item("allVideosTitle").frame.minX, 80, accuracy: 2, "the title is not at the left margin")
    XCTAssertEqual(item("menu-rocket").frame.minX, 80, accuracy: 2, "the menus do not start at the left margin")
    XCTAssertFalse(item("filterBroadcasts").exists, "a filter button is on the page")
    XCTAssertTrue(headings().contains { $0.count > 4 && $0.range(of: "[0-9]{4}$", options: .regularExpression) != nil }, "no month heading")
  }

  private func assertUpReachesTheMenusAndDownReturns() {
    press(.up)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Up did not reach All Rockets")
    _ = eventually(1) { false }
    press(.down)
    XCTAssertTrue(eventually(5) { self.still("sample-1").hasFocus }, "Down did not return to the first still")
  }

  private func assertBackFromFarDownReachesTheYearMenuAtTheTop() {
    press(.down, times: 8)
    XCTAssertFalse(isOnScreen(still("sample-1")), "the page did not scroll")
    press(.menu)
    XCTAssertTrue(eventually(10) { self.isFocused("menu-year") }, "Back did not reach the Year menu")
    XCTAssertTrue(isOnScreen(still("sample-1")), "the page is not at the top")
  }

  private func assertAYearNarrowsThePageAndAllYearsBringsEverythingBack(year: Int, inYear: [Item], total: Int) throws {
    choose(String(year), in: "menu-year")
    XCTAssertEqual(count, "\(inYear.count) videos", "the count does not follow the year")
    XCTAssertEqual(word("menu-year"), String(year), "the year menu does not name \(year)")
    XCTAssertTrue(headings().contains { $0.hasSuffix(String(year)) && $0.count > 4 }, "no month heading of \(year)")
    var grid: [CGRect] = []
    let laidOut = eventually(5) {
      grid = inYear.prefix(5).map { self.still($0.id).frame }
      return grid[1].minX > grid[0].minX && abs(grid[3].minY - grid[0].minY) <= 2 && grid[4].minY > grid[0].maxY
    }
    XCTAssertTrue(laidOut, "the stills of \(year) are not four to a row: \(grid)")
    press(.down)
    let first = try XCTUnwrap(inYear.first).id
    XCTAssertTrue(eventually(5) { self.still(first).hasFocus }, "Down did not reach the first still of \(year)")
    XCTAssertTrue(isOnScreen(still(first)), "the first still is off the screen: \(still(first).frame)")
    focusMenu("menu-year")
    choose("All Years", in: "menu-year")
    XCTAssertEqual(count, "\(total) videos", "All Years did not bring every video back")
  }

  private func assertStarshipNarrowsItsLaunchesAndBackClosesTheSiteMenu(launches: Int) {
    _ = eventually(1) { false }
    press(.left)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-site") }, "Left did not reach the site menu")
    press(.left)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Left did not reach All Rockets")
    choose("Starship", in: "menu-rocket")
    XCTAssertEqual(count, "\(launches) launches", "the count does not follow the rocket")
    XCTAssertEqual(word("menu-rocket"), "Starship", "the rocket menu does not name Starship")
    XCTAssertTrue(headings().contains { $0.range(of: "^[0-9]{4}$", options: .regularExpression) != nil }, "no year heading")
    press(.right)
    XCTAssertTrue(isFocused("menu-site"), "Right did not reach the site menu")
    press(.select)
    XCTAssertTrue(choice("Catch Tower").appears(within: 5), "Catch Tower is missing")
    XCTAssertTrue(choice("All Landing Sites").exists, "All Landing Sites is not on offer")
    XCTAssertFalse(choice("Drone Ship").exists, "Drone Ship is on offer with no launch there")
    XCTAssertFalse(choice("On Land").exists, "On Land is on offer with no launch there")
    press(.menu)
    XCTAssertTrue(choice("Catch Tower").vanishes(within: 5), "Back did not close the menu")
    XCTAssertTrue(allVideos.exists, "Back left the page")
    XCTAssertTrue(eventually(5) { self.isFocused("menu-site") }, "focus left the menu button")
    XCTAssertEqual(count, "\(launches) launches", "Back changed the choice")
  }

  private func assertBackReachesTheGalleryAndTheNextVisitStartsWide() {
    press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not reach the Gallery")
    XCTAssertTrue(eventually(5) { self.app.buttons["allVideos"].hasFocus }, "focus is not on the All Videos card")
    press(.select)
    XCTAssertTrue(allVideos.appears(within: 10), "All Videos did not open again")
    XCTAssertEqual(word("menu-rocket"), "All Rockets", "the rocket menu is not on All Rockets")
    XCTAssertEqual(word("menu-year"), "Recent", "the year menu is not on Recent")
  }

  func testAtTheLargestTextEveryButtonAndChoiceLiesInsideTheSafeArea() async throws {
    let items = try await listing().filter { $0.kind == "broadcast" }
    app.launchArguments = ["-AATReset", "YES"]
    try await openAllVideos(extra: ["-AATTextSize", "largest"])
    let inside = { (frame: CGRect, what: String) in
      XCTAssertGreaterThanOrEqual(frame.minX, 79.5, "\(what) \(frame)")
      XCTAssertLessThanOrEqual(frame.maxX, 1840.5, "\(what) \(frame)")
      XCTAssertGreaterThanOrEqual(frame.minY, 59.5, "\(what) \(frame)")
      XCTAssertLessThanOrEqual(frame.maxY, 1020.5, "\(what) \(frame)")
    }
    for id in ["menu-rocket", "menu-site", "menu-year", "menu-videos"] {
      XCTAssertTrue(item(id).exists, "\(id) is missing")
      XCTAssertGreaterThan(item(id).frame.minY, item("launchCount").frame.maxY - 1, "\(id) is not under the title")
    }
    XCTAssertEqual(item("allVideosSearch").frame.minY, item("menu-rocket").frame.minY, accuracy: 1, "Search is on a line of its own")
    press(.up)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-rocket") }, "Up did not reach the first menu")
    for id in ["menu-rocket", "menu-site", "menu-year", "menu-videos"] {
      if !isFocused(id) { press(.right) }
      XCTAssertTrue(eventually(5) { self.isFocused(id) }, "\(id) has no focus")
      inside(item(id).frame, id)
      press(.select)
      let first = app.cells.firstMatch
      XCTAssertTrue(first.appears(within: 5), "\(id) did not open")
      for menuItem in app.cells.allElementsBoundByIndex { inside(menuItem.frame, "a choice of \(id)") }
      press(.menu)
      XCTAssertTrue(first.vanishes(within: 5), "\(id) did not close")
      XCTAssertTrue(eventually(5) { self.isFocused(id) }, "focus did not return to \(id)")
    }
    press(.left)
    XCTAssertTrue(eventually(5) { self.isFocused("menu-year") }, "Left did not return to the Year menu")
    choose(String(yearTwoBack), in: "menu-year")
    let ids = newest(in: yearTwoBack, of: items).prefix(4).map(\.id)
    XCTAssertEqual(ids.count, 4, "fewer than four videos in the year")
    var grid: [CGRect] = []
    let threeAcross = eventually(5) {
      grid = ids.filter { self.still($0).exists }.map { self.still($0).frame }
      guard grid.count >= 3, abs(grid[2].minY - grid[0].minY) <= 2, grid[2].maxX <= 1840.5 else { return false }
      return grid.count == 3 || grid[3].minY > grid[0].maxY
    }
    XCTAssertTrue(threeAcross, "the stills are not three to a row inside the safe area: \(grid)")
  }

  func testTheListGrowingWhileAStillIsInFocusKeepsFocusOnItAndChangesTheNumberAndTheMenus() async throws {
    try await openAllVideos(scenario: "nothing-live")
    let before = count
    XCTAssertFalse(item("menu-rocket").exists, "the rocket menu is there before the history")
    press(.down, times: 2)
    let focused = focusedButtonID(in: app)
    XCTAssertFalse(focused.isEmpty, "no still has focus")
    try await DevServer.control(["scenario": "two-lists"])
    XCTAssertTrue(eventually(40) { self.item("menu-year").exists }, "the page did not grow")
    XCTAssertNotEqual(count, before, "the count did not change")
    XCTAssertTrue(item("menu-rocket").exists, "the Rocket menu did not come")
    XCTAssertTrue(still(focused).hasFocus, "focus left \(focused)")
    XCTAssertTrue(isOnScreen(still(focused)), "\(focused) left the screen")
    XCTAssertEqual(word("menu-rocket"), "All Rockets", "the rocket menu is not on All Rockets")
  }
}

extension FindLaunchTests {
  func testABroadcastEndingAfterScrollingDownAndBackLeavesAStillInFocusAndOnScreen() async throws {
    app.launchArguments = ["-AATReset", "YES"]
    try await openAllVideos(scenario: "nothing-live")
    press(.down, times: 3)
    press(.right, times: 3)
    let before = count
    try await DevServer.control(["golive": "sample-2"])
    XCTAssertTrue(eventually(30) { self.count != before }, "the broadcast did not go live")
    _ = eventually(2) { false }
    press(.up, times: 2)
    _ = eventually(2) { false }
    let held = focusedButtonID(in: app)
    XCTAssertTrue(held.hasPrefix("sample-"), "no still has focus before the end: \(held)")
    let frame = still(held).frame
    try await DevServer.control(["end": "sample-2"])
    let moved = { !self.still(held).exists || !self.still(held).hasFocus || self.still(held).frame != frame }
    XCTAssertTrue(eventually(30, moved), "the broadcast did not end")
    _ = eventually(2) { false }
    XCTAssertTrue(still(held).exists && still(held).hasFocus, "no focus on \(held) after the list changed")
    XCTAssertTrue(isOnScreen(still(held)), "\(held) is off the screen: \(still(held).frame)")
    press(.menu)
    XCTAssertTrue(gallery.appears(within: 5), "Back did not reach the Gallery")
  }

  func testAListChangeThatLeavesTheFocusedStillOnScreenDoesNotMoveIt() async throws {
    try await openAllVideos(scenario: "nothing-live")
    press(.down)
    _ = eventually(2) { false }
    let held = focusedButtonID(in: app)
    let frame = still(held).frame
    let before = count
    try await DevServer.control(["remove": "sample-20"])
    XCTAssertTrue(eventually(40) { self.count != before }, "the list did not change")
    _ = eventually(2) { false }
    XCTAssertTrue(still(held).hasFocus, "focus left \(held)")
    XCTAssertEqual(still(held).frame, frame, "\(held) moved")
  }
}

extension FindLaunchTests {
  func testPostedVideosAreChosenHereGiveUpTheRocketAndStayChosenInTheGallery() async throws {
    try await openAllVideos()
    focusMenu("menu-rocket")
    choose("Falcon 9", in: "menu-rocket")
    XCTAssertEqual(word("menu-videos"), "Broadcasts", "the menu names posted videos, which no rocket has")
    press(.right, times: 3)
    choose("Posted Videos", in: "menu-videos")
    XCTAssertEqual(word("menu-rocket"), "All Rockets", "the rocket stayed and left nothing to show")
    XCTAssertTrue(eventually(5) { self.still("sample-6").exists && !self.still("sample-1").exists }, "the page shows \(count)")
    press(.menu)
    XCTAssertTrue(gallery.appears(within: 10), "Back did not return to the Gallery")
    XCTAssertTrue(still("sample-6").appears(within: 5), "the Gallery does not follow the choice")
    XCTAssertFalse(still("sample-1").exists, "a broadcast is in the Gallery")
  }

  func testBackAfterABroadcastWentLiveLandsAtTheTopAndWatchLiveIsUpAndRightOfTheMenus() async throws {
    try await openAllVideos()
    press(.down, times: 7)
    try await DevServer.control(["golive": "sample-2"])
    let watchLive = app.buttons["watchLive"]
    XCTAssertTrue(watchLive.appears(within: 30), "the notice did not come")
    _ = eventually(1) { false }
    press(.menu)
    XCTAssertTrue(eventually(10) { self.isFocused("menu-year") }, "Back did not reach the Year menu")
    XCTAssertTrue(eventually(2) { abs(self.item("menu-year").frame.minY - 172) < 5 }, "the page is not at its top: \(item("menu-year").frame)")

    press(.up)
    XCTAssertTrue(eventually(5) { watchLive.hasFocus }, "Up from a menu did not reach Watch Live")
    press(.down)
    XCTAssertTrue(eventually(5) { !watchLive.hasFocus }, "Down did not leave Watch Live")
    if !isFocused("menu-rocket") { press(.up) }
    press(.right, times: 6)
    XCTAssertTrue(eventually(5) { watchLive.hasFocus }, "Right along the menus did not reach Watch Live")
  }
}
