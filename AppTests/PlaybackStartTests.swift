import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class PlaybackStartTests: XCTestCase {
  private func cannotPlay(_ fixture: PlaybackFixture) -> Bool {
    guard case .leavePlayer(alert: .cannotPlay) = fixture.requests.requests.last else { return false }
    return fixture.requests.leaves == 1
  }

  private func started(
    _ video: Video = .recorded, options: WatchOptions = WatchOptions(), place: Double? = nil,
    lender: (any PlayerLender)? = nil, player: FakePlayer = FakePlayer(),
    features: [any PlayerFeature.Type] = [ResumePlace.self]
  ) throws -> PlaybackFixture {
    let fixture = try PlaybackFixture.make(
      video: video, options: options, lender: lender, featureTypes: features, player: player, test: self
    )
    fixture.player.duration = 600
    if let place { fixture.places.save(place, for: video.id) }
    fixture.startAndAttach()
    return fixture
  }

  func testARecordingThatNeverStartedLeavesWithTheAlertWhenThereIsNoOtherAddress() async throws {
    let fixture = try started(features: [PlaybackFailure.self])
    fixture.player.send(.failed("bad"))
    await settle()
    XCTAssertTrue(cannotPlay(fixture))
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testAFailedCaptionedStreamTriesThePlainAddressOnceThenLeaves() async throws {
    let fixture = try started(.captioned, features: [PlaybackFailure.self])
    XCTAssertEqual(fixture.player.loaded?.url, Video.captioned.captionedStreamURL)
    fixture.player.send(.failed("bad"))
    await settle()
    let plain = try XCTUnwrap(fixture.made.last)
    XCTAssertEqual(fixture.made.all.count, 1)
    XCTAssertTrue(fixture.model.player === plain)
    XCTAssertEqual(plain.loaded?.url, Video.captioned.streamURL)
    XCTAssertTrue(plain.wantsToPlay)
    XCTAssertTrue(fixture.player.isClosed)
    XCTAssertEqual(fixture.requests.leaves, 0)

    plain.send(.failed("bad again"))
    await settle()
    XCTAssertTrue(cannotPlay(fixture))
    XCTAssertEqual(fixture.made.all.count, 1)
  }

  func testARecordingThatPlayedFirstIsNotAFailureHere() async throws {
    let fixture = try started(.captioned, features: [PlaybackFailure.self])
    fixture.player.send(.firstFrame)
    fixture.player.send(.failed("late"))
    await settle()
    XCTAssertTrue(fixture.requests.requests.isEmpty)
    XCTAssertTrue(fixture.made.all.isEmpty)
  }

  func testABroadcastThatNeverStartedIsNotAFailureHere() async throws {
    let fixture = try started(.live, features: [PlaybackFailure.self])
    fixture.player.send(.failed("bad"))
    await settle()
    XCTAssertTrue(fixture.requests.requests.isEmpty)
  }

  func testABorrowedRecordingThatWasPlayingIsNotAFailureHere() async throws {
    let player = FakePlayer()
    player.play()
    let fixture = try started(lender: RecordingLender(), player: player, features: [PlaybackFailure.self])
    player.send(.failed("bad"))
    await settle()
    XCTAssertTrue(fixture.requests.requests.isEmpty)
  }

  func testASavedPlaceIsOpenedAtOnceTheVideoIsReady() async throws {
    let fixture = try started(place: 300)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
    XCTAssertEqual(fixture.player.state, .playing)
  }

  func testASavedPlaceReachedAfterTheAppWentAwayStaysPaused() async throws {
    let fixture = try started(place: 300)
    fixture.model.scenePhaseChanged(.background)
    fixture.model.scenePhaseChanged(.active)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
    XCTAssertFalse(fixture.player.wantsToPlay, "the video plays by itself")
  }

  func testAPlaceFromTheScreenWinsOverTheSavedOne() async throws {
    let fixture = try started(options: WatchOptions(startAt: 50), place: 300)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [50])
  }

  func testASavedPlaceUnderAMinuteIsNoPlaceAndOneFromAMinuteOnIsOpened() async throws {
    let brief = try started(place: 59)
    brief.player.send(.ready)
    let longer = try started(place: 61)
    longer.player.send(.ready)
    await settle()
    XCTAssertTrue(brief.player.seekTargets.isEmpty)
    XCTAssertEqual(brief.infoTitles, [])
    XCTAssertEqual(longer.player.seekTargets, [61])
  }

  func testAPlaceFromTheScreenUnderAMinuteStaysExact() async throws {
    let fixture = try started(options: WatchOptions(startAt: 30), place: 59)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [30])
  }

  func testNoPlaceNoJumpAndNoPlayFromStart() async throws {
    let fixture = try started()
    fixture.player.send(.ready)
    await settle()
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
    XCTAssertEqual(fixture.infoTitles, [])
  }

  func testABroadcastAndABorrowedPlayerAreNeverMoved() async throws {
    let live = try started(.live, place: 300)
    live.player.send(.ready)
    let borrowedPlayer = FakePlayer()
    borrowedPlayer.play()
    let borrowed = try started(place: 300, lender: RecordingLender(), player: borrowedPlayer)
    borrowedPlayer.send(.ready)
    await settle()
    XCTAssertTrue(live.player.seekTargets.isEmpty)
    XCTAssertTrue(borrowed.player.seekTargets.isEmpty)
  }

  func testAPlayerOverAKeptSplitStillResumesAtTheSavedPlace() async throws {
    let fixture = try started(options: WatchOptions(isOverSplit: true), place: 300)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
  }

  func testAPlaceAtOrPastTheEndIsLeftAlone() async throws {
    let fixture = try started(options: WatchOptions(startAt: 600))
    fixture.player.send(.ready)
    await settle()
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
  }

  func testAReadyThatFollowsTheFirstFrameStillMovesTheVideo() async throws {
    let fixture = try started(place: 300)
    fixture.player.send(.firstFrame)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
  }

  func testOnlyTheFirstReadyMovesTheVideo() async throws {
    let fixture = try started(place: 300)
    fixture.player.send(.ready)
    await settle()
    fixture.player.send(.firstFrame)
    fixture.player.send(.ready)
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [300])
  }

  func testPlayFromStartIsOfferedWithAPlaceAndSeeksToTheStart() async throws {
    let fixture = try started(place: 300)
    await fixture.tick()
    XCTAssertEqual(fixture.infoTitles, ["Watch from Start"])
    try trigger(XCTUnwrap(fixture.surface.infoViewActions.first))
    await settle()
    XCTAssertEqual(fixture.player.seekTargets, [0])
  }

  func testTheFallbackPlayerStartsAtTheSavedPlaceToo() async throws {
    let fixture = try started(.captioned, place: 200, features: [PlaybackFailure.self, ResumePlace.self])
    fixture.player.send(.failed("bad"))
    await settle()
    let plain = try XCTUnwrap(fixture.made.last)
    plain.send(.ready)
    await settle()
    XCTAssertEqual(plain.seekTargets, [200])
    XCTAssertTrue(fixture.player.seekTargets.isEmpty)
  }
}
