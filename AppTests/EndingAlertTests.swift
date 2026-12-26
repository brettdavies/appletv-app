import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class EndingAlertTests: XCTestCase {
  private typealias Feed = ManifestFeed

  private func opened(_ live: [String], onto screen: String) async throws -> AppFixture {
    let fixture = try AppFixture(featureTypes: [Reconnecting.self], test: self)
    fixture.serve(Feed.data(live.map { Feed.live($0) }))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == screen }
    XCTAssertTrue(ok, "opened on \(fixture.model.screen.name)")
    for player in fixture.bin.players { player.send(.firstFrame) }
    await settle()
    return fixture
  }

  private func end(_ players: [FakePlayer], in fixture: AppFixture, now videos: [[String: Any]]) async {
    for player in players { player.state = .waiting }
    fixture.serve(Feed.data(videos))
    await fixture.refreshCatalog()
    for player in players where !player.isClosed { player.send(.ended) }
    await settle()
  }

  private func buttons(_ fixture: AppFixture) async throws -> [String] {
    _ = await waitUntil { fixture.model.alert != nil }
    let alert = try XCTUnwrap(fixture.model.alert, "no alert on \(fixture.model.screen.name)")
    return [alert.title, fixture.model.next(after: alert)?.title].compactMap(\.self)
  }

  func testABroadcastThatEndsInThePlayerIsNamedWithTheMostUsefulWayOnFirst() async throws {
    let cases: [(now: [[String: Any]], first: [String])] = [
      ([Feed.video("v1", stream: false), Feed.live("v2")], ["Watch Live"]),
      ([Feed.video("v1")], ["Watch from Start"]),
      ([Feed.video("v1", stream: false), Feed.video("v0")], ["Watch Next Video"]),
      ([Feed.video("v1", stream: false)], []),
    ]
    for item in cases {
      let fixture = try await opened(["v1"], onto: "player")
      await end(fixture.bin.players, in: fixture, now: item.now)
      XCTAssertEqual(fixture.model.screen.name, "gallery")
      let shown = try await buttons(fixture)
      XCTAssertEqual(shown, ["Title v1 has ended"] + item.first)
      XCTAssertEqual(fixture.openPlayers, 0)
    }
  }

  func testWhenEveryPictureHasEndedTheAlertSaysSoWithTheControlsOpenOrOneInFullScreen() async throws {
    for fullScreen in [false, true] {
      let fixture = try await opened(["v1", "v2"], onto: "multiview")
      let multiview = try XCTUnwrap(fixture.model.multiview)
      if fullScreen { fixture.model.openTile("v2") } else { multiview.openControls(.first) }
      if case let .player(player, _) = fixture.model.screen { player.start() }
      await end(
        fixture.bin.players, in: fixture,
        now: [Feed.video("v1", stream: false), Feed.video("v2", stream: false), Feed.live("v3")]
      )
      XCTAssertEqual(fixture.model.screen.name, "gallery")
      let shown = try await buttons(fixture)
      XCTAssertEqual(shown, ["Title v2 has ended", "Watch Live"], "full screen: \(fullScreen)")
    }
  }

  func testAStreamThatEndsBeforeTheListSaysSoStillOffersTheRecording() async throws {
    let fixture = try await opened(["v1"], onto: "player")
    fixture.serve(Feed.data([Feed.video("v1")]))
    fixture.bin.players[0].send(.ended)
    let shown = try await buttons(fixture)
    XCTAssertEqual(shown, ["Title v1 has ended", "Watch from Start"])
  }

  func testAListThatDoesNotAnswerHoldsTheAlertBackForTwoSecondsAtMost() async throws {
    let fixture = try await opened(["v1"], onto: "player")
    fixture.fetcher.reply(.hang)
    fixture.bin.players[0].send(.ended)
    await settle()
    XCTAssertNil(fixture.model.alert)
    await fixture.advance(by: 2)
    let shown = try await buttons(fixture)
    XCTAssertEqual(shown, ["Title v1 has ended"])
  }

  func testTryingAgainAfterTheBroadcastEndedSaysThatItEnded() async throws {
    let fixture = try AppFixture(featureTypes: [Reconnecting.self], test: self)
    fixture.serve(Feed.data([Feed.video(Video.live.id, stream: false)]))
    fixture.model.start()
    let ok = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    fixture.model.handle(.watch(.live, WatchOptions()))
    if case let .player(model, _) = fixture.model.screen { model.start() }
    await settle()
    fixture.bin.players[0].fail("gone")
    let left = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(left, "it stayed on \(fixture.model.screen.name)")
    let shown = try await buttons(fixture)
    XCTAssertEqual(shown, ["\(Video.live.shortName) has ended"])
  }

  func testAVideoThatCannotPlayOffersToTryAgainFirst() async throws {
    let fixture = try await AppFixture.inTheList(test: self)
    fixture.model.handle(.watch(.recorded, WatchOptions()))
    fixture.model.handle(.leavePlayer(alert: .cannotPlay(.recorded)))
    let shown = try await buttons(fixture)
    XCTAssertEqual(shown, ["This Video Can't Play", "Try Again"])
    try fixture.model.handle(XCTUnwrap(fixture.model.next(after: XCTUnwrap(fixture.model.alert))).request)
    guard case let .player(model, _) = fixture.model.screen else { return XCTFail("it was not tried again") }
    XCTAssertEqual(model.video.id, Video.recorded.id)
  }

  func testAVideoThatFailsTwiceSaysItMayBeGoneAndOffersTheNextOne() async throws {
    let fixture = try AppFixture(featureTypes: [PlaybackFailure.self], test: self)
    fixture.serve(Feed.data([Feed.video("v1", minutesAgo: 60), Feed.video("v2", minutesAgo: 90)]))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name == "gallery" }
    XCTAssertTrue(ok)
    try fixture.model.handle(.watch(XCTUnwrap(fixture.catalog.state.catalog?.videos.first { $0.id == "v1" }), WatchOptions()))
    for attempt in 1 ... 2 {
      guard case let .player(model, _) = fixture.model.screen else { return XCTFail("attempt \(attempt) did not open") }
      model.start()
      await settle()
      fixture.bin.players.last?.fail("gone")
      _ = await waitUntil { fixture.model.alert != nil }
      let alert = try XCTUnwrap(fixture.model.alert)
      let next = try XCTUnwrap(fixture.model.next(after: alert))
      XCTAssertEqual(next.title, attempt == 1 ? "Try Again" : "Watch Next Video")
      if attempt == 2 { XCTAssertEqual(fixture.model.message(of: alert), "Title v1 may have been taken down. Next is Title v2.") }
      fixture.model.handle(next.request)
    }
    guard case let .player(model, _) = fixture.model.screen else { return XCTFail("the next video did not open") }
    XCTAssertEqual(model.video.id, "v2")
  }

  func testSomethingLiveDuringAModeCanBeWatchedFromTheControlsAndBackReturnsToThePictures() async throws {
    let rig = try TogetherPageRig(live: true, test: self)
    try rig.serveFiles()
    let multiview = try await rig.opened(choosing: ["a", "b"])
    rig.giveDates(to: ["a", "b"])
    await rig.walk(1)
    XCTAssertTrue(multiview.together.isOn)
    multiview.liveLine = LiveLine(videoID: "now", title: "Title now", canAdd: false)
    multiview.openControls(.first)
    XCTAssertEqual(multiview.focusRequest?.target, .button(.watchBroadcast))
    multiview.performLater(.watchBroadcast)
    guard case let .player(model, _) = rig.model.screen else { return XCTFail("not playing") }
    XCTAssertEqual(model.video.id, "now")
    rig.model.handle(.leavePlayer(alert: nil))
    XCTAssertTrue(rig.model.multiview === multiview)
    XCTAssertTrue(multiview.together.isOn)
    XCTAssertFalse(multiview.controls.isOpen)
  }
}
