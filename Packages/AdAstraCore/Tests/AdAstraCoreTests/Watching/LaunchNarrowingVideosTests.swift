@testable import AdAstraCore
import XCTest

final class LaunchNarrowingVideosTests: XCTestCase {
  private typealias Build = NarrowingBuilder

  private let posted = VideoFilters(showsBroadcasts: false, showsVideos: true)

  func testARocketShowsBroadcastsWhateverTheSavedChoiceAndTheMenuSaysSo() {
    XCTAssertEqual(Build.page(Build.fleet(), filters: posted).videoKinds, posted)
    let page = Build.page(Build.fleet(), filters: posted, LaunchChoice(rocket: .falcon9))
    XCTAssertEqual(page.videoKinds, .firstChoice)
    XCTAssertFalse(page.videos.isEmpty)
  }

  func testChoosingPostedVideosGivesUpARocketAndASiteThatHaveNone() {
    let narrowed = LaunchChoice(rocket: .falcon9, site: .land, year: .allYears)
    for kinds in VideoFilters.choices where kinds.showsVideos {
      XCTAssertEqual(narrowed.showing(kinds), LaunchChoice(year: .allYears))
      XCTAssertTrue(Build.page(Build.fleet(), filters: kinds, narrowed.showing(kinds)).videos.contains { $0.kind == .postedVideo })
    }
    XCTAssertEqual(narrowed.showing(.firstChoice), narrowed)
  }

  func testAYearWithoutPostedVideosGivesWay() {
    let page = Build.page(Build.fleet(), filters: posted, LaunchChoice(year: .year(2024)))
    XCTAssertEqual(Build.ids(page), ["film"])
  }

  func testTheMenuNeedsAVideoOfEachKind() {
    XCTAssertTrue(Build.page(Build.fleet()).showsVideoKindsMenu)
    XCTAssertFalse(Build.page(Build.fleet(without: ["film"])).showsVideoKindsMenu)
    XCTAssertFalse(Build.page(Build.catalog([Build.posted("film", "2026-12-22T18:00:00Z")])).showsVideoKindsMenu)
  }
}
