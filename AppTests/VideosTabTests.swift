import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import SwiftUI
import XCTest

@MainActor
final class VideosTabTests: XCTestCase {
  private func entries(finished: Int, live: Bool = false) -> [PlaybackManifest.Entry] {
    var list = (1 ... finished).map {
      PlaybackManifest.Entry(
        id: "old\($0)", state: "ended", stream: PlaybackManifest.address("old\($0)"), age: 3600 * Double($0 + 1)
      )
    }
    if live {
      list.append(PlaybackManifest.Entry(id: "now", state: "live", stream: PlaybackManifest.address("now"), age: 60))
    }
    return list
  }

  private func opened(_ list: [PlaybackManifest.Entry]) async throws -> PlaybackFixture {
    let fixture = try PlaybackFixture.make(featureTypes: [VideosTab.self], test: self)
    await fixture.publish(list, started: false)
    fixture.startAndAttach()
    return fixture
  }

  private func tab(_ fixture: PlaybackFixture) throws -> UIHostingController<VideosTabView> {
    try XCTUnwrap(fixture.surface.customInfoViewControllers.first as? UIHostingController<VideosTabView>)
  }

  func testTheTabIsOneControllerNamedVideosAssignedOnceAcrossTicks() async throws {
    let fixture = try await opened(entries(finished: 3))
    XCTAssertEqual(fixture.surface.customInfoViewControllers.count, 1)
    let first = try tab(fixture)
    XCTAssertEqual(first.title, "Videos")
    await fixture.tick(3)
    XCTAssertTrue(try tab(fixture) === first, "a tick built another controller")
    XCTAssertEqual(fixture.surface.assignments.tabs, 1, "the tab was assigned again")
  }

  func testTheRowHoldsTheNewestTwentyWithTheLiveVideoFirst() async throws {
    let fixture = try await opened(entries(finished: 25, live: true))
    let row = fixture.model.services.galleryRow(at: fixture.model.services.time.now)
    XCTAssertEqual(row.count, 20)
    XCTAssertEqual(row.first?.id, "now")
    XCTAssertEqual(row[1].id, "old1")
  }

  func testChoosingAnotherVideoAsksToWatchItAndChoosingThePlayingOneAsksForNothing() async throws {
    let fixture = try await opened(entries(finished: 3))
    let state = try tab(fixture).rootView.state
    let other = try XCTUnwrap(fixture.model.services.catalog.state.catalog?.videos.first { $0.id == "old2" })

    state.onChoose(other)
    state.onChoose(fixture.model.video)

    XCTAssertEqual(fixture.watched.map(\.video.id), ["old2"])
  }

  func testTheRowIsWorkedOutAgainWhenTheLiveEntryExpiresByTimeAlone() async throws {
    let fixture = try await opened(entries(finished: 2, live: true))
    let state = try tab(fixture).rootView.state
    let before = state.now
    XCTAssertEqual(state.services.galleryRow(at: state.now).first?.id, "now")

    await fixture.time.advance(by: VideoList.liveEntryLifetime + 1)
    await fixture.tick()

    XCTAssertGreaterThan(state.now, before, "the tab kept its old time")
    XCTAssertEqual(state.services.galleryRow(at: state.now).map(\.id), ["old1", "old2"])
  }

  func testAChoiceThatHidesEverythingEmptiesTheRowAndTheTabSaysWhy() async throws {
    let fixture = try await opened(entries(finished: 2))
    let services = fixture.model.services
    services.preferences.filters = VideoFilters(showsBroadcasts: false)
    XCTAssertTrue(services.galleryRow(at: services.time.now).isEmpty)
    XCTAssertEqual(
      TroubleRules.tabLine(
        catalog: services.catalog.state.catalog, filters: services.preferences.filters, now: services.time.now
      ),
      "Broadcasts are off in All Videos."
    )
  }

  func testTheTabIsTallerAtTheLargestTextAndItsWidthStaysTheSame() async throws {
    let fixture = try await opened(entries(finished: 1))
    let size = try tab(fixture).preferredContentSize
    XCTAssertEqual(size.height, VideosTabView.height(largeText: false))
    XCTAssertEqual(size.width, VideosTabView.width)
    XCTAssertLessThan(VideosTabView.height(largeText: false), VideosTabView.height(largeText: true))
  }
}
