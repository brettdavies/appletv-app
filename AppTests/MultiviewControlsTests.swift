import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewControlsTests: XCTestCase {
  private func started(_ count: Int = 4, soundOn: String? = nil) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), soundOn: soundOn, test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testTheControlsStartClosedWithTwoOrMore() async throws {
    let rig = try await started(2)
    XCTAssertFalse(rig.model.controls.isOpen)
    XCTAssertFalse(rig.model.controls.replaces)
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v1"))
    await rig.advance(30)
    XCTAssertFalse(rig.model.controls.isOpen)
  }

  func testDownFromTheBottomPictureOpensTheControlsOnTheFirstVideoInTheRowAndNeverOnRemove() async throws {
    let rig = try await started(2)
    await rig.publish(live: 2)
    rig.model.downPressed(on: "v2")
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["old1", "old2"])
    XCTAssertEqual(rig.model.focusRequest?.target, .row("old1"))
  }

  func testAChoiceChangedWhileTheControlsAreOpenChangesTheRowAndALiveVideoStays() async throws {
    let rig = try await started(2)
    rig.preferences.filters = VideoFilters()
    await rig.publish(live: 3)
    rig.model.downPressed(on: "v2")
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["v3", "old1", "old2"])
    XCTAssertEqual(rig.model.controls.heading, "Add Video")
    rig.preferences.filters = VideoFilters(showsBroadcasts: false, showsVideos: true)
    await rig.tick()
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["v3"])
    XCTAssertEqual(rig.model.controls.heading, "Add Video", "the choice was named in the heading")
    rig.preferences.filters = VideoFilters()
    await rig.tick()
    XCTAssertEqual(rig.model.controls.row.map(\.id), ["v3", "old1", "old2"])
    XCTAssertEqual(rig.model.controls.heading, "Add Video")
  }

  func testWithLaunchTogetherOnTheHeadingStaysPlainWhateverTheChoice() async throws {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], test: self)
    rig.model.openControls(.first)
    await rig.turnOn()
    XCTAssertTrue(rig.together.isOn)
    rig.rig.preferences.filters = VideoFilters(showsBroadcasts: false, showsVideos: true)
    rig.model.refreshControls()
    XCTAssertEqual(rig.model.controls.heading, "Add Video")
  }

  func testWithAnEmptyRowTheFirstFocusIsTheFirstButtonAndStillNeverRemove() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    XCTAssertTrue(rig.model.controls.row.isEmpty)
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.watchFromStart))
  }

  func testDownFromATopPictureOfFourLeavesTheControlsClosedAndFromABottomOneOpensThem() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v1")
    rig.model.downPressed(on: "v2")
    XCTAssertFalse(rig.model.controls.isOpen)
    rig.model.downPressed(on: "v4")
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testDownInThreeOpensTheControlsFromTheLargeAndTheLowerSmallPictureButNotTheUpperOne() async throws {
    let rig = try await started(3)
    rig.model.downPressed(on: "v2")
    XCTAssertFalse(rig.model.controls.isOpen)
    rig.model.downPressed(on: "v3")
    XCTAssertTrue(rig.model.controls.isOpen)
    rig.model.closeControls()
    rig.model.downPressed(on: "v1")
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testWithTheControlsOpenMovingOntoAnotherPictureMovesTheSoundAndTheControlsFollow() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v4")
    rig.model.moved(to: "v2")
    XCTAssertEqual(rig.model.soundID, "v2")
    XCTAssertEqual(rig.unmuted, ["v2"])
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.controls.subjectID, "v2")
    XCTAssertEqual(rig.model.controls.title, "Title v2")
  }

  func testPressingAPictureWithTheControlsOpenPutsFocusOnTheFirstButtonThatActsOnItAndRemoveTakesItOut() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v4")
    rig.model.moved(to: "v2")
    let removed = rig.fake("v2")
    XCTAssertFalse(rig.model.pressed("v2"), "a press with the controls open went full screen")
    XCTAssertEqual(rig.spoken.last, TileWords.controlsFor("Title v2"))
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.watchFromStart))
    rig.model.performLater(.remove)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v3", "v4"])
    XCTAssertTrue(removed.isClosed)
    XCTAssertEqual(rig.openPlayers, 3)
  }

  func testPressingAPictureWithTheControlsClosedMeansFullScreen() async throws {
    let rig = try await started(2)
    XCTAssertTrue(rig.model.pressed("v2"))
    XCTAssertFalse(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.soundID, "v2")
  }

  func testAPressOnAnEndedPictureOpensTheControlsOnPlayFromStart() async throws {
    let rig = try await started(2)
    await rig.publish(live: 2)
    await rig.publish(live: 2, ended: ["v1"])
    XCTAssertEqual(rig.tile("v1").phase, .ended)
    XCTAssertFalse(rig.model.pressed("v1"))
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.controls.buttons, [.playFromStart, .remove])
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.playFromStart))
  }

  func testAnEndedBroadcastTheNewestCatalogHasNoAddressForOffersOnlyRemoveAndFocusGoesToTheRow() async throws {
    let rig = try await started(2)
    await rig.publish(live: 2)
    await rig.publish(live: 2, ended: ["v1"], address: false)
    XCTAssertFalse(rig.model.pressed("v1"))
    XCTAssertEqual(rig.model.controls.buttons, [.remove])
    XCTAssertEqual(rig.model.focusRequest?.target, .row("old1"))
  }

  func testAPictureThatWillNotPlayOffersTryAgainAndFocusGoesThere() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.fake("rec").fail("bad")
    await settle()
    XCTAssertFalse(rig.model.pressed("rec"))
    XCTAssertEqual(rig.model.controls.buttons, [.tryAgain, .remove])
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.tryAgain))
  }

  func testAPictureWhoseAddressTheRedirectCheckClosedOffersNoTryAgain() async throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.fake("rec").fail(StreamPlayer.redirectFailure)
    await settle()
    XCTAssertEqual(rig.tile("rec").phase, .cannotPlay)
    XCTAssertFalse(rig.model.pressed("rec"))
    XCTAssertEqual(rig.model.controls.buttons, [.remove])
  }

  func testALivePictureBehindTheEdgeOffersWatchLiveBeforeWatchFromStart() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    XCTAssertEqual(rig.model.controls.buttons, [.watchFromStart, .remove])
    rig.fake("v1").seekableRange = 0 ... 600
    rig.fake("v1").position = 100
    rig.model.moved(to: "v1")
    await rig.tick()
    XCTAssertEqual(rig.model.controls.buttons, [.watchLive, .watchFromStart, .remove])
  }

  func testARecordingOffersPlayFromStart() throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: recording, test: self)
    rig.start()
    rig.model.downPressed(on: "v2")
    rig.model.moved(to: "rec")
    XCTAssertEqual(rig.model.controls.buttons, [.playFromStart, .remove])
  }

  func testThreeShowingOffersMakeLargeOnTheSmallOnesOnly() async throws {
    let rig = try await started(3)
    rig.model.downPressed(on: "v3")
    XCTAssertFalse(rig.model.controls.buttons.contains(.makeLarge))
    rig.model.moved(to: "v2")
    XCTAssertEqual(rig.model.controls.buttons, [.watchFromStart, .makeLarge, .remove])
    rig.model.perform(.makeLarge)
    XCTAssertEqual(rig.model.tiles.first?.id, "v2")
    XCTAssertEqual(rig.model.soundID, "v2")
  }

  func testWithFourShowingTheHeadingSaysAPictureIsReplaced() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v4")
    rig.model.moved(to: "v2")
    XCTAssertEqual(rig.model.controls.heading, "Replace a Picture")
    XCTAssertTrue(rig.model.controls.replaces)
  }

  func testShowControlsGivesThePictureTheSoundAndOpensTheControlsOnTheFirstControl() async throws {
    let rig = try await started(2)
    XCTAssertFalse(rig.model.controls.isOpen)

    rig.model.showControls(for: "v2")

    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.soundID, "v2")
    XCTAssertEqual(rig.model.controls.title, "Title v2")
    XCTAssertEqual(rig.model.focusRequest?.target, rig.model.firstControlFocus())
  }

  func testShowControlsDoesNothingInFullScreen() async throws {
    let rig = try await started(2)
    _ = rig.model.enterFullScreen("v1")

    rig.model.showControls(for: "v2")

    XCTAssertFalse(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.soundID, "v1")
  }
}
