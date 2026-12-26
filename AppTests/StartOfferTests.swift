import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class StartOfferTests: XCTestCase {
  private static let past = ["Short Version, 2 min", "Keep Watching"]

  func testAPastLaunchFromTheStartOffersShortVersionThenKeepWatchingAndLeavesAfterEightShownSeconds() async throws {
    let rig = try await StartOfferRig.make(test: self)
    XCTAssertEqual(rig.contextual, [])
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.past)
    await rig.tick(7)
    XCTAssertEqual(rig.contextual, Self.past)
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
    await rig.tick(20)
    XCTAssertEqual(rig.contextual, [])
  }

  func testAnOfferOnAVeryLongVideoStaysUntilAPress() async throws {
    let rig = try await StartOfferRig.make(video: .flown(seconds: StartOffer.longVideoSeconds), test: self)
    await rig.tick(60)
    XCTAssertEqual(rig.contextual, Self.past)
    rig.model.transportBar(visible: true)
    rig.model.transportBar(visible: false)
    await rig.tick()
    XCTAssertEqual(rig.contextual, [], "it came back after a press")
  }

  func testVoiceOverIsToldWhenItShowsAndOnlyOnce() async throws {
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick(3)
    XCTAssertEqual(rig.heard.words, ["Short Version is available."])
  }

  func testNoOfferForAResumedVideoOrOneWithAPlaceToStartAt() async throws {
    let resumed = try await StartOfferRig.make(place: 300, test: self)
    await resumed.tick(3)
    XCTAssertEqual(resumed.contextual, [])
    let placed = try await StartOfferRig.make(options: WatchOptions(startAt: 120), test: self)
    await placed.tick(3)
    XCTAssertEqual(placed.contextual, [])
  }

  func testAVideoLeftUnderAMinuteInStillOffersAndOneLeftAMinuteInDoesNot() async throws {
    let brief = try await StartOfferRig.make(place: 59, test: self)
    await brief.tick()
    XCTAssertEqual(brief.contextual, Self.past)
    let longer = try await StartOfferRig.make(place: 61, test: self)
    await longer.tick(3)
    XCTAssertEqual(longer.contextual, [])
  }

  func testNoOfferForAPostedVideoOrWhenTheScreenAsksForNone() async throws {
    let posted = try await StartOfferRig.make(video: .postedFlight(), test: self)
    await posted.tick(3)
    XCTAssertEqual(posted.contextual, [])
    let silent = try await StartOfferRig.make(options: WatchOptions(showsOffer: false), test: self)
    await silent.tick(3)
    XCTAssertEqual(silent.contextual, [])
  }

  func testNoOfferWhenTheLaunchHasNoShortVersion() async throws {
    let rig = try await StartOfferRig.make(events: [], test: self)
    await rig.tick(3)
    XCTAssertEqual(rig.contextual, [])
  }

  func testTheFileAtSevenSecondsStillOffersAndAtNineDoesNot() async throws {
    let early = try await StartOfferRig.make(fileArrives: false, test: self)
    await early.tick(6)
    await early.deliverFile()
    await early.tick()
    XCTAssertEqual(early.contextual, Self.past)

    let late = try await StartOfferRig.make(fileArrives: false, test: self)
    await late.tick(8)
    await late.deliverFile()
    await late.tick(3)
    XCTAssertEqual(late.contextual, [])
    XCTAssertTrue(late.model.feature(ShortVersion.self)?.isOffered == true)
  }

  func testKeepWatchingRemovesItChangesNothingElseAndItNeverComesBack() async throws {
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick()
    try await rig.press("Keep Watching")
    XCTAssertEqual(rig.contextual, [])
    await rig.tick(4)
    rig.model.transportBar(visible: true)
    rig.model.transportBar(visible: false)
    XCTAssertEqual(rig.contextual, [])
    XCTAssertEqual(rig.player.state, .playing)
    XCTAssertTrue(rig.player.seekTargets.isEmpty)
    XCTAssertTrue(rig.player.dateTargets.isEmpty)
    XCTAssertTrue(rig.requests.isEmpty)
  }

  func testBackRemovesItAndTheVideoPlaysOnAndItNeverComesBack() async throws {
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick()
    rig.model.backPressed()
    XCTAssertEqual(rig.contextual, [])
    XCTAssertEqual(rig.fixture.requests.leaves, 0)
    XCTAssertEqual(rig.player.state, .playing)
    await rig.tick(5)
    XCTAssertEqual(rig.contextual, [])
  }

  func testShortVersionStartsTheReelAndTheOfferGoes() async throws {
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick()
    try await rig.press(Self.past[0])
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
    XCTAssertEqual(rig.model.metadata.subtitle, "Short Version, 1 of 2")
    XCTAssertEqual(rig.player.dateTargets.count, 1)
  }

  func testTheControlsAndAPauseHoldItBackAndDoNotUseUpItsTime() async throws {
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick()
    rig.model.transportBar(visible: true)
    XCTAssertEqual(rig.contextual, [])
    await rig.tick(20)
    rig.model.transportBar(visible: false)
    XCTAssertEqual(rig.contextual, Self.past)
    rig.player.pause()
    await rig.tick(20)
    XCTAssertEqual(rig.contextual, [])
    rig.player.play()
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.past)
    await rig.tick(6)
    XCTAssertEqual(rig.contextual, Self.past)
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
  }

  func testTheOfferStaysWhileVoiceOverHoldsTheTimers() async throws {
    LiveOfferPresenter.holdsTimers = { true }
    addTeardownBlock { @MainActor in LiveOfferPresenter.holdsTimers = { AssistiveState.shared.holdsTimers } }
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick(30)
    XCTAssertEqual(rig.contextual, Self.past)
  }

  func testShortVersionStartedFromThePanelTakesTheOfferDown() async throws {
    let rig = try await StartOfferRig.make(test: self)
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.past)
    try await rig.choose("Short Version")
    await rig.tick()
    XCTAssertEqual(rig.contextual, [])
    rig.model.transportBar(visible: true)
    rig.model.transportBar(visible: false)
    XCTAssertEqual(rig.contextual, [])
  }

  func testAnotherBroadcastGoingLiveTakesTheOfferDownAndGoLiveOffersInstead() async throws {
    let rig = try await StartOfferRig.make(
      features: StartOfferRig.defaultFeatures + [GoLiveOffer.self], otherIs: "ended", test: self
    )
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.past)
    await rig.publishOther("live")
    XCTAssertEqual(rig.contextual, ["Watch Live", "Keep Watching"])
  }

  func testAnotherBroadcastGoingLiveBeforeTheFileArrivesMeansNoOfferAtAll() async throws {
    let rig = try await StartOfferRig.make(fileArrives: false, otherIs: "ended", test: self)
    await rig.tick(2)
    await rig.publishOther("live")
    await rig.deliverFile()
    await rig.tick(3)
    XCTAssertEqual(rig.contextual, [])
  }

  func testNoOfferInAPlayerOpenedOverTheSplit() async throws {
    let rig = try await StartOfferRig.make(options: WatchOptions(isOverSplit: true), test: self)
    await rig.tick(3)
    XCTAssertEqual(rig.contextual, [])
  }

  func testTheEightSecondsRunFromTheFirstPictureAndNothingShowsBeforeIt() async throws {
    let rig = try await StartOfferRig.make(firstFrame: false, test: self)
    await rig.tick(10)
    XCTAssertEqual(rig.contextual, [])
    rig.player.send(.firstFrame)
    await settle()
    await rig.tick()
    XCTAssertEqual(rig.contextual, Self.past)
  }
}
