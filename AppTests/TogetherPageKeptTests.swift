import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class TogetherPageKeptTests: XCTestCase {
  private func pageLeft(choosing chosen: [String]) async throws -> TogetherPageRig {
    let rig = try TogetherPageRig(landings: ["a": ["Ship Catch"], "b": ["Ship Catch"]], test: self)
    await rig.openPage()
    rig.choose(chosen)
    rig.model.leaveTogetherPage()
    return rig
  }

  func testEachPageKeepsItsOwnChoicesAfterBack() async throws {
    let rig = try await pageLeft(choosing: ["c", "b"])
    rig.model.handle(.landTogether)
    XCTAssertEqual(rig.together.choices.ids, [])
    XCTAssertEqual(rig.together.change(to: .ship, in: rig.fixture.catalog.state.catalog), 0)
    rig.choose(["a", "b"])
    rig.model.leaveTogetherPage()

    rig.model.handle(.launchTogether)
    XCTAssertEqual(rig.together.choices.ids, ["c", "b"], "the first page lost its choices")
    rig.model.leaveTogetherPage()
    rig.model.handle(.landTogether)
    XCTAssertEqual(rig.together.choices.ids, ["a", "b"], "the second page lost its choices")
    XCTAssertEqual(rig.together.mode, .land(.ship))
  }

  func testAPlayLinkOpenedOnThePageKeepsItsChoices() async throws {
    let rig = try TogetherPageRig(test: self)
    await rig.openPage()
    rig.choose(["b", "c"])

    try rig.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/d")))
    XCTAssertEqual(rig.model.screen.name, "player")
    rig.model.handle(.leavePlayer(alert: nil))
    rig.model.handle(.launchTogether)

    XCTAssertEqual(rig.together.choices.ids, ["b", "c"])
  }

  func testAPageOpenedFromAVideoLeavesTheKeptChoicesAlone() async throws {
    let rig = try await pageLeft(choosing: ["b", "c"])
    let video = try XCTUnwrap(rig.services.catalog.state.catalog?.videos.first { $0.id == "d" })
    rig.model.handle(.watch(video, WatchOptions()))
    rig.model.handle(.launchTogetherWith(video))
    XCTAssertEqual(rig.together.choices.ids, ["d"])
    rig.model.leaveTogetherPage()
    rig.model.handle(.leavePlayer(alert: nil))

    rig.model.handle(.launchTogether)

    XCTAssertEqual(rig.together.choices.ids, ["b", "c"])
  }

  func testAKeptLaunchThatCanNoLongerTakePartIsDropped() async throws {
    let rig = try await pageLeft(choosing: ["a", "b", "c"])
    rig.fixture.serve(rig.catalogData(leavingOut: ["b"]))
    await rig.fixture.catalog.refresh()

    rig.model.handle(.launchTogether)

    XCTAssertEqual(rig.together.choices.ids, ["a", "c"])
  }

  func testAChangeOfKindSaysWhatItTookOutUntilTheNextPress() async throws {
    let rig = try TogetherPageRig(landings: ["a": ["Booster Catch", "Ship Catch"], "b": ["Booster Catch"]], test: self)
    await rig.openLandPage()
    rig.choose(["a", "b"])
    _ = rig.together.change(to: .ship, in: rig.fixture.catalog.state.catalog)
    XCTAssertEqual(rig.together.removedLine, "1 launch removed, no ship landing.")
    rig.choose(["c"])
    XCTAssertNil(rig.together.removedLine)
  }
}
