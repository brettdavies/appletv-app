import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class MultiviewDoublePressTests: XCTestCase {
  private struct Case {
    let name: String
    /// nil adds the first video in the row.
    let button: ControlButton?
    let make: @MainActor () async throws -> MultiviewRig
  }

  private func live(_ count: Int) async throws -> MultiviewRig {
    let rig = try MultiviewRig(live: MultiviewVideos.live(count), test: self)
    rig.start()
    rig.show()
    await settle()
    await rig.publish(live: count)
    rig.model.openControls(.first)
    return rig
  }

  private func behind() async throws -> MultiviewRig {
    let rig = try await live(2)
    rig.fake("v1").seekableRange = 50 ... 600
    rig.fake("v1").position = 100
    await rig.tick()
    return rig
  }

  private func recording(fails: Bool) async throws -> MultiviewRig {
    let video = MultiviewVideos.video("rec", minutesAgo: 600, live: false)
    let rig = try MultiviewRig(live: MultiviewVideos.live(2), first: video, test: self)
    rig.start()
    if fails { rig.fake("rec").fail("bad") } else { rig.show() }
    await settle()
    rig.model.moved(to: "rec")
    rig.model.openControls(.first)
    return rig
  }

  private func together(on button: ControlButton? = nil) async throws -> MultiviewRig {
    let rig = try await TogetherRig.make(showing: [LandFlights.a, LandFlights.b, LandFlights.c], test: self)
    if let button {
      await rig.perform(button)
      await rig.play(5)
    }
    rig.model.openControls(.first)
    return rig.rig
  }

  /// What Select does on the control or picture that focus was last sent to.
  private func select(_ rig: MultiviewRig) throws {
    switch try XCTUnwrap(rig.model.focusRequest?.target) {
    case let .tile(id): if rig.model.pressed(id) { _ = rig.model.enterFullScreen(id) }
    case let .row(id): try rig.model.add(XCTUnwrap(rig.model.controls.row.first { $0.id == id }))
    case let .button(button): rig.model.perform(button)
    }
  }

  private func state(_ rig: MultiviewRig) -> String {
    let model = rig.model
    let tiles = model.tiles.map { "\($0.id):\(rig.fake($0.id).seekTargets.count):\(rig.fake($0.id).starts.count)" }
    return """
    \(tiles) players=\(rig.made.all.count) focus=\(String(describing: model.focusRequest)) open=\(model.controls.isOpen) \
    full=\(model.fullScreenID ?? "none") mode=\(model.together.isOn ? "\(model.together.mode)" : "off")
    """
  }

  func testASecondSelectRightAfterOneThatActedChangesNothing() async throws {
    let cases = [
      Case(name: "Add with three", button: nil) { try await self.live(3) },
      Case(name: "Add with four", button: nil) { try await self.live(4) },
      Case(name: "Remove", button: .remove) { try await self.live(3) },
      Case(name: "Remove while on", button: .remove) { try await self.together(on: .launchTogether) },
      Case(name: "Make Large", button: .makeLarge) {
        let rig = try await self.live(3)
        rig.model.moved(to: "v2")
        return rig
      },
      Case(name: "Watch Live", button: .watchLive) { try await self.behind() },
      Case(name: "Watch from Start", button: .watchFromStart) { try await self.behind() },
      Case(name: "Watch from Start, recorded", button: .playFromStart) { try await self.recording(fails: false) },
      Case(name: "Try Again", button: .tryAgain) { try await self.recording(fails: true) },
      Case(name: "Launch Together", button: .launchTogether) { try await self.together() },
      Case(name: "the other mode", button: .landTogether) { try await self.together(on: .launchTogether) },
      Case(name: "Liftoff", button: .liftoff) { try await self.together(on: .launchTogether) },
      Case(name: "Landing", button: .landing) { try await self.together(on: .landTogether) },
      Case(name: "Next Moment", button: .nextMoment) { try await self.together(on: .launchTogether) },
    ]
    for item in cases {
      let rig = try await item.make()
      await rig.advance(1)
      let untouched = state(rig)
      if let button = item.button {
        XCTAssertTrue(rig.model.controls.buttons.contains(button), "\(item.name) is not offered")
        rig.model.perform(button)
      } else {
        try rig.model.add(XCTUnwrap(rig.model.controls.row.first))
      }
      await rig.advance(0.3)
      let before = state(rig)
      XCTAssertNotEqual(before, untouched, "\(item.name): the first press did nothing")
      try select(rig)
      await settle()
      XCTAssertEqual(state(rig), before, item.name)
    }
  }

  func testASecondSelectRightAfterOneOnAPictureActsOnNoButton() async throws {
    let rig = try await live(3)
    rig.model.moved(to: "v2")
    XCTAssertFalse(rig.model.pressed("v2"))
    XCTAssertEqual(rig.model.focusRequest?.target, .button(.watchFromStart))
    await rig.advance(0.3)
    let before = state(rig)
    try select(rig)
    XCTAssertEqual(state(rig), before)
    await rig.advance(0.3)
    try select(rig)
    XCTAssertNotEqual(state(rig), before, "the hold did not end")
  }

  func testASelectAfterHalfASecondWorksAgain() async throws {
    let rig = try await live(2)
    try select(rig)
    await rig.advance(0.6)
    try select(rig)
    XCTAssertEqual(rig.model.tiles.map(\.id), ["v1", "v2", "old1", "old2"])
  }
}
