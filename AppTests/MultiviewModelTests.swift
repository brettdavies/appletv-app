import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewModelTests: XCTestCase {
  private func rig(_ count: Int = 4, soundOn: String? = nil) throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), soundOn: soundOn, test: self)
    rig.start()
    return rig
  }

  func testFiveLiveOpenTheNewestFourWithTheSoundOnTheNewest() throws {
    let rig = try rig(5)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "v3", "v4"])
    XCTAssertEqual(rig.made.all.count, 4)
    XCTAssertEqual(rig.unmuted, ["v1"])
    XCTAssertEqual(rig.prioritized, ["v1"])
    XCTAssertEqual(rig.model.moreLine, "1 more broadcast is live. Press Up to see it.")
    for tile in rig.model.tiles {
      XCTAssertEqual(rig.fake(tile.id).maximumHeight, 1080)
      XCTAssertEqual(rig.fake(tile.id).forwardBuffer, 10)
      XCTAssertEqual(rig.fake(tile.id).loaded?.url, tile.video.streamURL)
      XCTAssertEqual(rig.fake(tile.id).wantsToPlay, true)
    }
  }

  func testTheMoreLiveLineShowsWithTwoPictures() throws {
    let rig = try rig(3)
    rig.model.perform(.remove)
    XCTAssertEqual(rig.model.tiles.count, 2)
    XCTAssertEqual(rig.model.moreLine, TileWords.moreLive(1))
  }

  func testANamedVideoBeyondTheNewestFourReplacesTheOldestAndHasTheSound() throws {
    let rig = try rig(5, soundOn: "v5")
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "v3", "v5"])
    XCTAssertEqual(rig.unmuted, ["v5"])
  }

  func testMovingToAPictureMovesTheSoundAtOnceAndLeavesExactlyOneUnmuted() throws {
    let rig = try rig()
    rig.model.moved(to: "v3")
    XCTAssertEqual(rig.unmuted, ["v3"])
    XCTAssertEqual(rig.prioritized, ["v3"])
    XCTAssertEqual(rig.model.soundID, "v3")
  }

  func testTheTileSpeaksItsTitleStateAndPlace() throws {
    let rig = try rig(2)
    XCTAssertEqual(rig.model.spoken(rig.tile("v1")), "Title v1, live, sound on, 1 of 2")
    XCTAssertEqual(rig.model.spoken(rig.tile("v2")), "Title v2, live, 2 of 2")
  }

  func testFullScreenDetachesEveryTileLendsOneWithNoLimitsAndTheOthersKeepPlayingMuted() throws {
    let rig = try rig()
    rig.show()
    let lent = try XCTUnwrap(rig.model.enterFullScreen("v2"))
    XCTAssertTrue(rig.model.tiles.allSatisfy { !$0.isAttached && !$0.showsPicture })
    XCTAssertEqual(lent.id, "v2")
    XCTAssertNil(rig.fake("v2").maximumHeight)
    XCTAssertEqual(rig.fake("v2").forwardBuffer, 0)
    XCTAssertEqual(rig.unmuted, ["v2"])
    for id in ["v1", "v3", "v4"] {
      XCTAssertEqual(rig.fake(id).state, .playing)
      XCTAssertEqual(rig.fake(id).maximumHeight, 1080)
      XCTAssertEqual(rig.fake(id).forwardBuffer, 10)
    }
    XCTAssertEqual(rig.model.fullScreenID, "v2")
  }

  func testBackFromFullScreenReattachesEveryTileAndRestoresTheSplitLimits() throws {
    let rig = try rig()
    _ = rig.model.enterFullScreen("v3")
    rig.model.exitFullScreen()
    XCTAssertTrue(rig.model.tiles.allSatisfy(\.isAttached))
    XCTAssertNil(rig.model.fullScreenID)
    XCTAssertEqual(rig.model.soundID, "v3")
    for tile in rig.model.tiles {
      XCTAssertEqual(rig.fake(tile.id).maximumHeight, 1080)
      XCTAssertEqual(rig.fake(tile.id).forwardBuffer, 10)
    }
    XCTAssertEqual(rig.unmuted, ["v3"])
  }

  func testOnlyOneTileCanBeFullScreenAndAMovementDuringItDoesNotMoveTheSound() throws {
    let rig = try rig()
    _ = rig.model.enterFullScreen("v1")
    XCTAssertNil(rig.model.enterFullScreen("v2"))
    rig.model.moved(to: "v2")
    XCTAssertEqual(rig.model.soundID, "v1")
  }

  func testAFullScreenSwapPutsTheNewPlayerInTheTileAndClosesTheOldOneAndReturnLimitsIt() throws {
    let rig = try rig()
    _ = rig.model.enterFullScreen("v1")
    let old = rig.fake("v1")
    let new = FakePlayer()
    rig.model.playerSwapped(from: old, to: new)
    XCTAssertTrue(old.isClosed)
    XCTAssertTrue(rig.tile("v1").player === new)
    XCTAssertNil(new.maximumHeight)
    rig.model.exitFullScreen()
    XCTAssertEqual(new.maximumHeight, 1080)
    XCTAssertEqual(new.forwardBuffer, 10)
    XCTAssertFalse(new.isMuted)
  }

  func testTenRoundsOfFullScreenAndBackNeverHoldMoreThanFourPlayersAndClosingLeavesNone() throws {
    let rig = try rig(4)
    for round in 1 ... 10 {
      let id = "v\(round % 4 + 1)"
      _ = rig.model.enterFullScreen(id)
      XCTAssertLessThanOrEqual(rig.openPlayers, 4)
      rig.model.exitFullScreen()
      XCTAssertLessThanOrEqual(rig.openPlayers, 4)
    }
    XCTAssertEqual(rig.made.all.count, 4)
    rig.model.close()
    XCTAssertEqual(rig.openPlayers, 0)
  }

  func testOneVideoAloneIsOneTileInTheFirstTwoFrame() throws {
    let recording = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: [], first: recording, test: self)
    rig.start()
    XCTAssertEqual(rig.model.tiles.map(\.id), ["rec"])
    XCTAssertEqual(rig.model.session.frames.count, 1)
    XCTAssertEqual(rig.made.all.count, 1)
  }
}
