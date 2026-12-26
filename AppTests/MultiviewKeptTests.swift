import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewKeptTests: XCTestCase {
  private typealias Feed = ManifestFeed

  private func arranged() async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data([Feed.live("v1", minutesAgo: 10), Feed.live("v2", minutesAgo: 20), Feed.video("old")]))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "multiview" }
    XCTAssertTrue(ok, "the split did not open")
    let split = try XCTUnwrap(fixture.model.multiview)
    try split.addLater(video("old", in: fixture))
    split.moved(to: "old")
    split.performLater(.makeLarge)
    XCTAssertEqual(split.tiles.map(\.id), ["old", "v2", "v1"])
    fixture.model.handle(.gallery(focus: nil))
    XCTAssertEqual(fixture.openPlayers, 0)
    return fixture
  }

  private func video(_ id: String, in fixture: AppFixture) throws -> Video {
    try XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == id })
  }

  private func pictures(_ fixture: AppFixture) -> [String]? { fixture.model.multiview?.tiles.map(\.id) }

  private func publish(_ videos: [[String: Any]], to fixture: AppFixture) async {
    fixture.serve(Feed.data(videos, generatedAt: "2026-12-23T19:59:50Z"))
    await fixture.catalog.refresh()
    await settle()
  }

  func testMultiviewOpensAgainAsTheViewerLeftItAndABroadcastThatStartedMeanwhileIsOffered() async throws {
    let fixture = try await arranged()
    await publish(
      [Feed.live("new", minutesAgo: 1), Feed.live("v1", minutesAgo: 10), Feed.live("v2", minutesAgo: 20), Feed.video("old")],
      to: fixture
    )
    try fixture.model.handle(.multiview(.with(video("new", in: fixture))))
    XCTAssertEqual(pictures(fixture), ["old", "v2", "v1"])
    XCTAssertEqual(fixture.model.multiview?.soundID, "old")
    XCTAssertEqual(fixture.model.multiview?.moreLine, "1 more broadcast is live. Press Down to see it.")
  }

  func testABroadcastThatEndedMeanwhileDropsOutAndWithOneLeftMultiviewOpensAsNew() async throws {
    let fixture = try await arranged()
    await publish([Feed.live("v1", minutesAgo: 10), Feed.video("v2", minutesAgo: 20), Feed.video("old")], to: fixture)
    try fixture.model.handle(.multiview(.with(video("v1", in: fixture))))
    XCTAssertEqual(pictures(fixture), ["old", "v1"])
    fixture.model.handle(.gallery(focus: nil))
    await publish([Feed.video("v1", minutesAgo: 10), Feed.video("v2", minutesAgo: 20), Feed.video("old")], to: fixture)
    try fixture.model.handle(.multiview(.with(video("v2", in: fixture))))
    XCTAssertEqual(pictures(fixture), ["v2"])
  }

  func testWithTwoLiveTheGalleryKeepsItsMultiviewButtonWhileTheArrangementCanComeBack() async throws {
    let fixture = try await arranged()
    func hasButton(_ ids: String...) throws -> Bool {
      try fixture.model.topLine(live: ids.map { try video($0, in: fixture) }, nextLaunch: nil, hasVideos: true).hasMultiview
    }
    XCTAssertTrue(try hasButton("v1", "v2"), "nothing leads back to the arrangement")
    await publish([Feed.live("new", minutesAgo: 1), Feed.live("v1", minutesAgo: 10)], to: fixture)
    XCTAssertFalse(try hasButton("new", "v1"), "the button opens what Watch Live opens")
  }

  func testAnArrangementOfOnlyTheLiveBroadcastsHasNoButtonOfItsOwn() async throws {
    let fixture = try await arranged()
    try fixture.model.handle(.multiview(.with(video("old", in: fixture))))
    let split = try XCTUnwrap(fixture.model.multiview)
    split.moved(to: "old")
    split.performLater(.remove)
    XCTAssertEqual(pictures(fixture), ["v2", "v1"])
    fixture.model.handle(.gallery(focus: nil))
    let live = try ["v1", "v2"].map { try video($0, in: fixture) }
    XCTAssertFalse(fixture.model.topLine(live: live, nextLaunch: nil, hasVideos: true).hasMultiview)
  }

  func testFromThePlayerOnlyAnArrangementWithItsVideoComesBack() async throws {
    let fixture = try await arranged()
    let (v1, other) = try (video("v1", in: fixture), Video.recorded)
    fixture.model.handle(.watch(other, WatchOptions()))
    fixture.model.handle(.multiview(.with(other)))
    XCTAssertEqual(pictures(fixture), [other.id, "v1", "v2"])
    fixture.model.handle(.gallery(focus: nil))
    fixture.model.handle(.watch(v1, WatchOptions()))
    fixture.model.handle(.multiview(.with(v1)))
    XCTAssertEqual(pictures(fixture), ["old", "v2", "v1"], "a split nobody changed took the place of the arrangement")
    XCTAssertEqual(fixture.model.multiview?.soundID, "v1")
  }
}
