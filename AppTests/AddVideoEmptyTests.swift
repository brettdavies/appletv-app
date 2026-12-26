import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class AddVideoEmptyTests: XCTestCase {
  private let postedOnly = VideoFilters(showsBroadcasts: false, showsVideos: true)
  private let words = "Broadcasts are off in All Videos."

  private func opened(
    _ filters: VideoFilters, also extra: [Flight] = [], live: [Video] = [], together: Bool = false, open: Bool = true
  ) async throws -> MultiviewModel {
    let rig = try await TogetherRig.make(showing: [Flights.a, Flights.b], also: extra, liveInCatalog: live, test: self)
    rig.model.services.preferences.filters = filters
    if together { await rig.turnOn() }
    if open { rig.model.openControls(.first) }
    return rig.model
  }

  func testWhenTheChoiceHidesTheOnlyVideosLeftToAddTheRowSaysSo() async throws {
    let multiview = try await opened(postedOnly, also: [Flights.c])

    XCTAssertTrue(multiview.controls.row.isEmpty)
    XCTAssertEqual(AddVideoRow.emptyWords(in: multiview), words)
  }

  func testSomethingLiveKeepsTheRowAndSaysNothing() async throws {
    let live = MultiviewVideos.video("v9", minutesAgo: 1)

    let multiview = try await opened(postedOnly, also: [Flights.c], live: [live])

    XCTAssertEqual(multiview.controls.row.map(\.id), ["v9"])
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }

  func testAChoiceThatHidesNothingLeftToAddStaysAsItIs() async throws {
    for filters in [VideoFilters.firstChoice, VideoFilters()] {
      let multiview = try await opened(filters)
      XCTAssertTrue(multiview.controls.row.isEmpty, "everything is already shown")
      XCTAssertNil(AddVideoRow.emptyWords(in: multiview), "\(filters)")
    }
  }

  func testWithTheModeOnAnEmptyRowStaysAsItIs() async throws {
    let multiview = try await opened(postedOnly, also: [Flights.c], together: true)

    XCTAssertTrue(multiview.together.isOn)
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }

  func testClosedControlsSayNothing() async throws {
    let multiview = try await opened(postedOnly, also: [Flights.c], open: false)

    XCTAssertFalse(multiview.controls.isOpen)
    XCTAssertNil(AddVideoRow.emptyWords(in: multiview))
  }
}
