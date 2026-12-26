import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class LinkTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func linked(
    _ link: String, _ videos: [[String: Any]], launches: [[String: Any]] = []
  ) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    fixture.serve(Feed.data(videos, launches: launches))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
    XCTAssertTrue(ok)
    fixture.model.handle(.settings)
    try fixture.model.handle(url: XCTUnwrap(URL(string: link)))
    await settle()
    return fixture
  }

  private func playing(_ fixture: AppFixture) -> Video? {
    if case let .player(model, _) = fixture.model.screen { model.video } else { nil }
  }

  func testEachLinkFormOpensWhatItNames() async throws {
    let videos = [Feed.live("now"), Feed.video("old"), Feed.video("clip", kind: "posted-video")]
    let launches = [Feed.launch("launch-1")]
    var fixture = try await linked("adastratv://play/clip", [Feed.video("old"), Feed.video("clip")])
    XCTAssertEqual(playing(fixture)?.id, "clip")
    XCTAssertNil(fixture.model.openingStill)
    fixture = try await linked("adastratv://play/old", videos)
    XCTAssertEqual(playing(fixture)?.id, "old", "a finished video plays as a recording")
    XCTAssertNil(fixture.model.openingStill)
    fixture = try await linked("adastratv://play/now", videos)
    XCTAssertEqual(playing(fixture)?.id, "now")
    XCTAssertEqual(fixture.model.openingStill?.id, "now", "a live video opens under the still")
    fixture = try await linked("adastratv://countdown/launch-1", videos, launches: launches)
    guard case let .countdown(id) = fixture.model.screen else { return XCTFail(fixture.model.screen.name) }
    XCTAssertEqual(id, "launch-1")
    fixture = try await linked("adastratv://open", videos)
    XCTAssertEqual(playing(fixture)?.id, "now")
    XCTAssertEqual(fixture.bin.players.count, 2, "the link did not open the video")
  }

  func testAPostedVideoPlaysFromALinkOnANewInstallThatDoesNotListIt() async throws {
    let fixture = try await linked(
      "adastratv://play/clip", [Feed.video("old"), Feed.video("clip", kind: "posted-video")]
    )
    XCTAssertEqual(playing(fixture)?.id, "clip")
    XCTAssertEqual(playing(fixture)?.kind, .postedVideo)
    XCTAssertEqual(fixture.bin.players.count, 1)
  }

  func testPlayWithSeveralLiveOpensTheSplitWithThatOneHeard() async throws {
    let fixture = try await linked(
      "adastratv://play/older", [Feed.live("newer", minutesAgo: 1), Feed.live("older", minutesAgo: 30)]
    )
    XCTAssertEqual(fixture.model.screen.name, "multiview")
    XCTAssertEqual(fixture.model.multiview?.soundID, "older")
    XCTAssertEqual(Set(fixture.model.multiview?.tiles.map(\.id) ?? []), ["newer", "older"])
  }

  func testPlayWithMoreLiveThanFitGivesTheNamedVideoAPictureAndTheSound() async throws {
    let live = (1 ... 6).map { Feed.live("v\($0)", minutesAgo: Double($0)) }
    let fixture = try await linked("adastratv://play/v6", live)
    let tiles = fixture.model.multiview?.tiles.map(\.id) ?? []
    XCTAssertEqual(tiles.count, 4)
    XCTAssertTrue(tiles.contains("v6"))
    XCTAssertEqual(fixture.model.multiview?.soundID, "v6")
  }

  func testALinkThatNamesNothingPlayableOpensNoVideo() async throws {
    let nothing = [Feed.video("old"), Feed.video("gone", stream: false), Feed.video("later", state: "upcoming")]
    for link in [
      "adastratv://play/missing", "adastratv://video/missing", "adastratv://countdown/missing",
      "adastratv://play/gone", "adastratv://video/later", "adastratv://play/https://evil.example/a.m3u8",
      "adastratv://video/https%3A%2F%2Fevil.example%2Fa.m3u8", "adastratv://play/../../x",
    ] {
      let fixture = try await linked(link, nothing)
      XCTAssertTrue(fixture.bin.players.isEmpty, link)
    }
  }

  func testALinkToSomethingNoLongerListedSaysSo() async throws {
    for (link, words) in [
      ("adastratv://play/missing", "This video isn't available any more."),
      ("adastratv://countdown/missing", "This countdown isn't available any more."),
    ] {
      let fixture = try await linked(link, [Feed.video("old")])
      let alert = try XCTUnwrap(fixture.model.alert)
      XCTAssertEqual(alert.message, words)
      XCTAssertEqual(fixture.model.next(after: alert)?.title, "All Videos")
    }
    let fixture = try await linked("adastratv://play/old", [Feed.video("old")])
    XCTAssertNil(fixture.model.alert)
  }

  func testADeadLinkSaysSoOverWhatIsOpenAndLeavesItOpen() async throws {
    for videos in [[Feed.video("old")], [Feed.live("now"), Feed.video("old")]] {
      let fixture = try AppFixture(test: self)
      fixture.serve(Feed.data(videos))
      fixture.model.start()
      let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
      XCTAssertTrue(ok)
      fixture.model.handle(.watch(.recorded, WatchOptions()))
      let players = fixture.bin.players.count
      try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://countdown/missing")))
      await settle()
      XCTAssertEqual(playing(fixture)?.id, Video.recorded.id, "the video was closed")
      XCTAssertEqual(fixture.bin.players.count, players)
      XCTAssertEqual(fixture.model.alert?.title, "Countdown Not Available")
    }
  }

  func testTheAlertGoesWhenAnotherLinkOpensAVideo() async throws {
    let fixture = try await linked("adastratv://play/missing", [Feed.video("old")])
    XCTAssertNotNil(fixture.model.alert)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    await settle()
    XCTAssertEqual(playing(fixture)?.id, "old")
    XCTAssertNil(fixture.model.alert, "the alert is over the video")
  }

  func testALinkBeforeTheFirstAnswerWaitsForIt() async throws {
    let fixture = try AppFixture(test: self)
    try await fixture.startHanging(sleepers: 2)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    await fixture.advance(by: 2)
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(playing(fixture)?.id, "old")
    XCTAssertEqual(fixture.model.history, ["opening", "player"])
  }

  func testAnIdMissingFromTheSavedCopyWaitsForTheFreshOne() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/new")))
    await fixture.advance(by: 3)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "opening", "an id the saved copy lacks was treated as unknown")
    await fixture.advance(by: 2)
    fixture.answer(Feed.data([Feed.video("old"), Feed.video("new")]))
    let ok = await waitUntil { fixture.model.screen.name == "player" }
    XCTAssertTrue(ok)
    XCTAssertEqual(playing(fixture)?.id, "new")
  }

  func testAnIdTheSavedCopyLacksIsUnknownOnceTheWindowEndsWithNoFreshCopy() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/new")))
    await fixture.advance(by: 3)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "opening")
    await fixture.advance(by: 7)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the link kept the opening waiting past the window")
    XCTAssertNil(fixture.model.alert, "a video was called gone with only the saved list to go by")
  }

  func testALinkWaitingForTheFreshCopyIsSettledWhenTheConnectionDrops() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/new")))
    await fixture.advance(by: 3)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "opening")
    fixture.reachability.set(isOnline: false)
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok, "the opening kept waiting for a copy that cannot come")
  }

  func testALinkThatArrivesWithoutAConnectionIsDroppedNotKeptForLater() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.reachability.set(isOnline: false)
    var ok = await waitUntil { if case .noConnection = fixture.catalog.state { true } else { false } }
    XCTAssertTrue(ok)
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    fixture.reachability.set(isOnline: true)
    fixture.serve(Feed.data([Feed.live("now"), Feed.video("old")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery", "a link held offline took effect on reconnect")
  }

  func testALinkOpenedWhileReturningWinsOverTheReturnRules() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.scenePhaseChanged(.background)
    fixture.serve(Feed.data([Feed.live("now"), Feed.video("old")]))
    try fixture.model.handle(url: XCTUnwrap(URL(string: "adastratv://play/old")))
    fixture.model.scenePhaseChanged(.active)
    let returned = await waitUntil { fixture.fetcher.requests.count == 2 && !fixture.model.isReturning }
    XCTAssertTrue(returned)
    await settle()
    XCTAssertEqual(playing(fixture)?.id, "old")
    XCTAssertNil(fixture.model.openingStill)
    XCTAssertEqual(fixture.bin.players.count, 2, "the return rules opened the live video as well")
  }

  func testLinkParsing() throws {
    let cases: [(String, DeepLink?)] = [
      ("adastratv://open", .open), ("ADASTRATV://OPEN", .open), ("adastratv://play/abc-1", .play("abc-1")),
      ("adastratv://video/x_y-z", .video("x_y-z")), ("adastratv://countdown/launch-2", .countdown("launch-2")),
      ("adastratv://play", .open), ("adastratv://play/", .open), ("adastratv://play/a/b", .open),
      ("adastratv://play/a%20b", .open), ("adastratv://elsewhere/abc", .open), ("adastratv://user@play/abc", .open),
      ("adastratv://play/https://evil.example/x.m3u8", .open),
      ("adastratv://play/https%3A%2F%2Fevil.example", .open),
      ("adastratv://play/abc?stream=https://evil.example/x", .play("abc")),
      ("adastratv://play/\(String(repeating: "a", count: 64))", .play(String(repeating: "a", count: 64))),
      ("adastratv://play/\(String(repeating: "a", count: 65))", .open), ("adastratv://play/a.b", .open),
      ("https://example.com/play/abc", nil), ("other://open", nil),
    ]
    for (text, expected) in cases {
      XCTAssertEqual(try DeepLink(url: XCTUnwrap(URL(string: text))), expected, text)
    }
  }
}
