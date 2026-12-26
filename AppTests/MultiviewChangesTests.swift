import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewChangesTests: XCTestCase {
  private func started(_ count: Int) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    await rig.publish(live: count)
    return rig
  }

  private func row(_ rig: MultiviewRig, _ id: String) throws -> Video {
    try XCTUnwrap(rig.model.controls.row.first { $0.id == id }, "\(id) is not in the row")
  }

  func testAddingFillsTheNextSpaceAndStartsOnlyTheNewPlayer() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    try rig.model.add(row(rig, "old1"))
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "old1"])
    XCTAssertEqual(rig.made.all.count, 3)
    XCTAssertEqual(rig.openPlayers, 3)
    XCTAssertEqual(rig.unmuted.count, 1)
    XCTAssertEqual(rig.unmuted, [rig.model.soundID ?? ""])
    XCTAssertNotNil(rig.fake("old1").loaded)
    XCTAssertFalse(rig.model.controls.row.contains { $0.id == "old1" })
    XCTAssertEqual(rig.model.focusRequest?.target, .row("old2"))
  }

  func testAFifthVideoReplacesThePictureTheViewerChoosesAndTheSoundStays() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v4")
    rig.model.focusMoved(to: .row("old1"))
    let replaced = rig.fake("v2")
    try rig.model.add(row(rig, "old1"))
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "v3", "v4"], "it replaced a picture before one was chosen")
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v1"))
    XCTAssertEqual(rig.model.controls.title, "Choose the picture to replace.")
    rig.model.focusMoved(to: .tile("v1"))
    rig.model.focusMoved(to: .tile("v2"))
    XCTAssertEqual(rig.model.soundID, "v1", "choosing moved the sound")
    rig.model.selectHold = nil
    XCTAssertFalse(rig.model.pressed("v2"))
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "old1", "v3", "v4"])
    XCTAssertEqual(rig.unmuted, ["v1"])
    XCTAssertTrue(replaced.isClosed)
    XCTAssertEqual(rig.made.all.count, 5)
    XCTAssertEqual(rig.openPlayers, 4)
    XCTAssertEqual(rig.model.focusRequest?.target, .row("v2"))
  }

  func testAPictureThatEndedIsReplacedInPlaceBeforeAnythingIsAppended() async throws {
    let rig = try await started(3)
    await rig.publish(live: 3, ended: ["v2"])
    XCTAssertFalse(rig.model.pressed("v2"))
    try rig.model.addLater(row(rig, "old1"))
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "old1", "v3"])
    XCTAssertEqual(rig.openPlayers, 3)
  }

  func testRemovingThePictureWithTheSoundGivesItToTheLastOneHeard() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v4")
    rig.model.moved(to: "v3")
    rig.model.moved(to: "v2")
    let removed = rig.fake("v2")
    rig.model.perform(.remove)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v3", "v4"])
    XCTAssertEqual(rig.model.soundID, "v3")
    XCTAssertEqual(rig.unmuted, ["v3"])
    XCTAssertTrue(removed.isClosed)
    XCTAssertEqual(rig.openPlayers, 3)
    XCTAssertEqual(rig.made.all.count, 4)
    XCTAssertEqual(rig.model.focusRequest?.target, .row("v2"))
  }

  func testRemoveNeverKeepsFocusWhenItIsTheOnlyButtonLeft() async throws {
    let rig = try MultiviewRig(live: MultiviewVideos.live(3), test: self)
    rig.start()
    rig.show()
    await settle()
    rig.model.downPressed(on: "v3")
    rig.model.moved(to: "v2")
    rig.model.moved(to: "v3")
    rig.fake("v2").fail("lost")
    await settle()
    XCTAssertEqual(rig.tile("v2").phase, .reconnecting)
    rig.model.perform(.remove)
    XCTAssertTrue(rig.model.controls.row.isEmpty)
    XCTAssertEqual(rig.model.controls.buttons.map(\.title), ["Remove"])
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v2"))
  }

  func testRemovingDownToOneVideoKeepsTheControlsOpenWithNoButtonsButTheRow() async throws {
    let rig = try await started(2)
    rig.model.downPressed(on: "v2")
    rig.model.moved(to: "v2")
    rig.model.perform(.remove)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1"])
    XCTAssertTrue(rig.model.controls.isOpen)
    XCTAssertEqual(rig.model.controls.buttons, [.watchFromStart])
    XCTAssertEqual(rig.model.focusRequest?.target, .row("v2"))
    await rig.advance(60)
    XCTAssertTrue(rig.model.controls.isOpen, "alone, the controls closed")
  }

  func testMakeLargeMovesThePictureToTheLargeSpaceAndTheSoundStays() async throws {
    let rig = try await started(3)
    rig.model.downPressed(on: "v3")
    rig.model.moved(to: "v3")
    let before = rig.made.all.count
    rig.model.perform(.makeLarge)
    XCTAssertEqual(rig.model.tiles.map(\.id).first, "v3")
    XCTAssertEqual(rig.model.soundID, "v3")
    XCTAssertEqual(rig.made.all.count, before, "making a picture large made a player")
    XCTAssertEqual(rig.openPlayers, 3)
    XCTAssertEqual(rig.model.focusRequest?.target, .tile("v3"))
  }

  func testRemovingTheLastUnfinishedPictureLeavesTheOtherOneAsTheSubjectWithItsRowAndFocus() async throws {
    let rig = try await started(2)
    await rig.publish(live: 2, ended: ["v1"])
    rig.model.downPressed(on: "v2")
    XCTAssertEqual(rig.model.soundID, "v2")
    rig.model.perform(.remove)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1"])
    XCTAssertEqual(rig.model.soundID, "v1")
    XCTAssertEqual(rig.model.controls.subjectID, "v1")
    XCTAssertFalse(rig.model.controls.row.isEmpty)
    XCTAssertEqual(rig.model.focusRequest?.target, .row("v2"))
  }

  func testTenRoundsOfAddingAndRemovingNeverHoldMoreThanFourPlayersAndClosingLeavesNone() async throws {
    let rig = try await started(4)
    var most = rig.openPlayers
    rig.model.downPressed(on: "v4")
    for _ in 1 ... 10 {
      try rig.model.add(XCTUnwrap(rig.model.controls.row.first))
      most = max(most, rig.openPlayers)
      rig.model.perform(.remove)
      most = max(most, rig.openPlayers)
      XCTAssertEqual(rig.openPlayers, rig.model.tiles.count)
    }
    XCTAssertLessThanOrEqual(most, 4)
    rig.model.close()
    XCTAssertEqual(rig.openPlayers, 0)
  }

  func testBackWhileChoosingWhatToReplaceReturnsToTheVideoAndChangesNothing() async throws {
    let rig = try await started(4)
    rig.model.downPressed(on: "v4")
    try rig.model.add(row(rig, "old1"))
    XCTAssertTrue(rig.model.closeControlsOnBack())
    XCTAssertTrue(rig.model.controls.isOpen, "Back closed the controls")
    XCTAssertEqual(rig.model.focusRequest?.target, .row("old1"))
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "v3", "v4"])
  }
}
