@testable import AdAstraCore
import XCTest

final class LaunchNarrowingCountLineTests: XCTestCase {
  private typealias Build = NarrowingBuilder

  private let broadcasts = VideoFilters.firstChoice
  private let postedOnly = VideoFilters(showsBroadcasts: false, showsVideos: true)

  private func line(_ catalog: Catalog, _ filters: VideoFilters, _ choice: LaunchChoice = LaunchChoice()) -> String {
    Build.page(catalog, filters: filters, choice).countLine
  }

  func testBroadcastsAloneCountAsBroadcasts() {
    XCTAssertEqual(line(Build.fleet(), broadcasts), "7 recent broadcasts")
  }

  func testPostedVideosAloneCountAsPostedVideos() {
    XCTAssertEqual(line(Build.fleet(), postedOnly), "1 recent posted video")
  }

  func testBothKindsCountAsVideos() {
    XCTAssertEqual(line(Build.fleet(), VideoFilters()), "8 recent videos")
  }

  func testAYearMenuOffRecentDoesNotSayRecent() {
    let choice = LaunchChoice(year: .allYears)

    XCTAssertEqual(line(Build.fleet(), broadcasts, choice), "9 broadcasts")
  }

  func testOneOfAKindIsSingular() {
    let one = Build.catalog([Build.broadcast("a", "2026-12-20T18:00:00Z"), Build.posted("b", "2026-12-21T18:00:00Z")])

    XCTAssertEqual(line(one, broadcasts), "1 broadcast")
    XCTAssertEqual(line(one, postedOnly), "1 posted video")
    XCTAssertEqual(line(Build.catalog([Build.broadcast("a", "2026-12-20T18:00:00Z")]), VideoFilters()), "1 broadcast")
  }

  func testWithNoPostedVideoAtAllNothingIsSaidAboutThem() {
    let three = Build.catalog((1 ... 3).map { Build.broadcast("b\($0)", "2026-12-1\($0)T18:00:00Z") })

    XCTAssertEqual(line(three, broadcasts), "3 broadcasts")
    XCTAssertEqual(line(three, VideoFilters()), "3 broadcasts")
    XCTAssertEqual(line(Build.catalog([Build.broadcast("a", "2026-12-20T18:00:00Z")]), broadcasts), "1 broadcast")
  }

  func testALiveBroadcastOnAPostedOnlyPageMakesTheWordVideos() {
    let catalog = Build.catalog([
      Build.broadcast("now", "2026-12-23T17:00:00Z", state: .live), Build.posted("a", "2026-12-20T18:00:00Z"),
      Build.posted("b", "2026-12-21T18:00:00Z"),
    ])

    XCTAssertEqual(line(catalog, postedOnly), "3 videos")
  }

  func testARocketOrSiteCountsLaunchesWhateverTheChoice() {
    for filters in [broadcasts, VideoFilters(), postedOnly] {
      XCTAssertEqual(line(Build.fleet(), filters, LaunchChoice(rocket: .falconHeavy)), "1 launch")
      XCTAssertEqual(line(Build.fleet(), filters, LaunchChoice(rocket: .falcon9)), "4 launches")
    }
  }

  func testTheModePagesKeepTheirCounts() {
    let page = LaunchNarrowing.togetherPage(
      in: Build.fleet(), choice: LaunchChoice(), now: Build.now, calendar: Build.calendar()
    )

    XCTAssertEqual(page.countLine, page.countLabel)
  }
}
