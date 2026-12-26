import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import AVFoundation
import SwiftUI
import XCTest

@MainActor
final class MultiviewLifecycleTests: XCTestCase {
  private func started(_ count: Int = 4) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testPlayPauseActsOnlyOnTheTileWithTheSound() async throws {
    let rig = try await started()
    rig.model.moved(to: "v2")
    rig.model.togglePlayPause()
    XCTAssertEqual(rig.made.all.filter { !$0.wantsToPlay }.count, 1)
    XCTAssertFalse(rig.fake("v2").wantsToPlay)
    rig.model.togglePlayPause()
    XCTAssertTrue(rig.fake("v2").wantsToPlay)
  }

  func testGoingToTheBackgroundPausesEveryTileAndReturningPlaysThemAtTheLiveEdge() async throws {
    let rig = try await started()
    for tile in rig.model.tiles { rig.fake(tile.id).seekableRange = 0 ... 100 }
    rig.model.scenePhaseChanged(.background)
    XCTAssertTrue(rig.made.all.allSatisfy { !$0.wantsToPlay })
    rig.model.resume()
    await settle()
    XCTAssertTrue(rig.made.all.allSatisfy(\.wantsToPlay))
    XCTAssertTrue(rig.made.all.allSatisfy { $0.seekTargets.last == 100 })
  }

  func testATileThePausedByTheViewerStaysPausedAfterTheBackground() async throws {
    let rig = try await started()
    rig.model.moved(to: "v2")
    rig.model.togglePlayPause()
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    XCTAssertFalse(rig.fake("v2").wantsToPlay)
    XCTAssertTrue(rig.fake("v1").wantsToPlay)
  }

  func testAPictureTheViewerPausedInFullScreenStaysPausedAfterTheBackgroundAndTheOthersPlay() async throws {
    let rig = try await started(2)
    _ = try XCTUnwrap(rig.model.enterFullScreen("v1"))
    rig.fake("v1").pause()
    rig.model.scenePhaseChanged(.background)
    rig.model.exitFullScreen()
    rig.model.resume()
    XCTAssertFalse(rig.fake("v1").wantsToPlay, "the paused picture played")
    XCTAssertTrue(rig.fake("v2").wantsToPlay)
  }

  func testAPictureLentAcrossTheBackgroundDoesNotPlayWhenItIsLentAgainAfterTheViewerPausedIt() async throws {
    let rig = try await started(2)
    _ = try XCTUnwrap(rig.model.enterFullScreen("v1"))
    rig.model.scenePhaseChanged(.background)
    rig.model.resume()
    rig.model.exitFullScreen()
    rig.fake("v1").pause()
    _ = try XCTUnwrap(rig.model.enterFullScreen("v1"))
    XCTAssertFalse(rig.fake("v1").wantsToPlay, "a note about the background played the picture")
  }

  func testTheCountDoesNotMoveInTheBackgroundAndTheAttemptStartsAgainOnReturn() async throws {
    let rig = try await started()
    rig.fake("v1").fail("down")
    let second = await rig.candidate(5)
    rig.model.scenePhaseChanged(.background)
    XCTAssertTrue(second.isClosed, "the attempt went on in the background")
    await rig.tick(30)
    XCTAssertEqual(rig.made.all.count, 5)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    rig.model.resume()
    let third = await rig.candidate(6)
    XCTAssertNotNil(third.loaded)
  }

  func testAnInterruptionThatEndsDoesNotRestartATileTheViewerPaused() async throws {
    let rig = try await started(2)
    rig.model.moved(to: "v2")
    rig.model.togglePlayPause()
    XCTAssertFalse(rig.fake("v2").wantsToPlay)
    NotificationCenter.default.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]
    )
    await settle()
    rig.fake("v1").state = .paused
    NotificationCenter.default.post(
      name: AVAudioSession.interruptionNotification, object: nil,
      userInfo: [
        AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue,
        AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue,
      ]
    )
    let resumed = await waitUntil { rig.fake("v1").state == .playing }
    XCTAssertTrue(resumed, "the tile the system stopped did not start again")
    XCTAssertEqual(rig.fake("v2").state, .paused, "a tile the viewer paused started again")
  }

  func testLeftAloneForEightSecondsTheTitlesLeaveAndAnyMoveBringsThemBack() async throws {
    let rig = try await started()
    XCTAssertFalse(rig.model.isIdle)
    await rig.time.advance(by: 7)
    await settle()
    XCTAssertFalse(rig.model.isIdle)
    await rig.time.advance(by: 1)
    await settle()
    XCTAssertTrue(rig.model.isIdle)
    XCTAssertFalse(rig.model.holdsTitles)
    rig.model.moved(to: "v2")
    XCTAssertFalse(rig.model.isIdle)
    XCTAssertTrue(rig.model.holdsTitles)
  }

  func testTheEightSecondsStartWithTheFirstPictureNotWithTheScreen() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    await rig.advance(20)
    XCTAssertTrue(rig.model.holdsTitles, "the titles left before a picture showed")
    rig.show(["v2"])
    await rig.advance(7.9)
    XCTAssertTrue(rig.model.holdsTitles)
    await rig.advance(0.2)
    XCTAssertFalse(rig.model.holdsTitles)
  }

  func testWhileTimersAreHeldTheTitlesNeverLeave() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.holdsTimers = true
    rig.start()
    await rig.time.advance(by: 60)
    await settle()
    XCTAssertFalse(rig.model.isIdle)
    XCTAssertTrue(rig.model.holdsTitles)
  }

  func testATileShowsItsSpinnerAfterTwoSecondsUntilItsPictureArrives() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), test: self)
    rig.start()
    await settle()
    await rig.time.advance(by: 1.9)
    await settle()
    XCTAssertFalse(rig.tile("v1").showsSpinner)
    await rig.time.advance(by: 0.2)
    await settle()
    XCTAssertTrue(rig.tile("v1").showsSpinner)
    rig.tile("v1").pictureChanged(true)
    XCTAssertFalse(rig.tile("v1").showsSpinner)
    XCTAssertTrue(rig.tile("v1").showsPicture)
  }

  func testAPictureIsNeverShownWhileTheTileIsDetached() async throws {
    let rig = try await started(2)
    rig.tile("v1").setAttached(false)
    rig.tile("v1").pictureChanged(true)
    XCTAssertFalse(rig.tile("v1").showsPicture)
    rig.tile("v1").setAttached(true)
    rig.tile("v1").pictureChanged(true)
    XCTAssertTrue(rig.tile("v1").showsPicture)
  }
}
