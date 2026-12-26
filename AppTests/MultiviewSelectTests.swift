import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewSelectTests: XCTestCase {
  private func started(_ count: Int = 2, first: Video? = nil) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), first: first, test: self)
    rig.start()
    rig.show()
    await settle()
    return rig
  }

  func testOnePictureAloneGoesFullScreenOnSelectWhileTheControlsStayOpenUnderIt() async throws {
    let rig = try await started(1)
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.focusRequest?.target, rig.model.firstControlFocus())

    XCTAssertTrue(rig.model.pressed("v1"), "Select on the only picture did not go full screen")
    XCTAssertTrue(rig.model.controls.isOpen)
  }

  func testOnePictureThatEndedKeepsTheWayToItsButtons() async throws {
    let rig = try await started(1)
    await rig.publish(live: 1)
    await rig.publish(live: 1, ended: ["v1"])
    XCTAssertEqual(rig.tile("v1").phase, .ended)
    XCTAssertFalse(rig.model.pressed("v1"))
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.playFromStart))
  }

  func testOnePictureThatIsReconnectingKeepsTheWayToItsButtons() async throws {
    let rig = try await started(1)
    rig.fake("v1").fail("down")
    _ = await rig.candidate(2)
    XCTAssertEqual(rig.tile("v1").phase, .reconnecting)
    XCTAssertFalse(rig.model.pressed("v1"))
  }

  func testTwoPicturesWithTheControlsOpenStillDoNotGoFullScreen() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    XCTAssertFalse(rig.model.pressed("v2"))
  }

  func testASelectJustAfterTheControlsClosedByThemselvesDoesNothing() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    await rig.advance(ControlRules.closeSeconds + 0.1)
    XCTAssertFalse(rig.model.controls.isOpen)

    await rig.advance(0.8)
    XCTAssertFalse(rig.model.pressed("v2"), "a Select 0.9 seconds after the close went full screen")
    XCTAssertFalse(rig.model.controls.isOpen, "a late Select opened the controls")
    XCTAssertEqual(rig.model.soundID, "v1", "a late Select moved the sound")
  }

  func testABackJustAfterTheControlsClosedByThemselvesStaysInMultiview() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    await rig.advance(ControlRules.closeSeconds + 0.1)
    XCTAssertFalse(rig.model.controls.isOpen)
    await rig.advance(0.8)
    XCTAssertTrue(rig.model.closeControlsOnBack(), "a Back 0.8 seconds after the close left Multiview")
    await rig.advance(0.3)
    XCTAssertFalse(rig.model.closeControlsOnBack(), "a Back 1.1 seconds after the close was dropped")
  }

  func testASelectMoreThanASecondAfterTheControlsClosedByThemselvesGoesFullScreen() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    await rig.advance(ControlRules.closeSeconds + 0.1)
    await rig.advance(1.0)
    XCTAssertTrue(rig.model.pressed("v2"))
  }

  func testASelectAtOnceAfterBackClosedTheControlsGoesFullScreen() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    XCTAssertTrue(rig.model.closeControlsOnBack())
    XCTAssertTrue(rig.model.pressed("v2"))
  }

  func testTheLateSecondIsForgottenOnceTheControlsOpenAndCloseByBack() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    await rig.advance(ControlRules.closeSeconds + 0.1)
    rig.model.downPressed(on: "v2")
    XCTAssertTrue(rig.model.closeControlsOnBack())
    XCTAssertTrue(rig.model.pressed("v2"), "the earlier automatic close held back a Select after Back")
  }
}
