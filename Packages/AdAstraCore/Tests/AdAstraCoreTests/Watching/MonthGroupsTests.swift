@testable import AdAstraCore
import XCTest

final class MonthGroupsTests: XCTestCase {
  private let stream = URL(string: "https://example.com/a.m3u8")!

  private func calendar(_ zone: String = "America/Chicago") -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = Locale(identifier: "en_US")
    calendar.timeZone = TimeZone(identifier: zone)!
    return calendar
  }

  private func video(_ id: String, at date: String, live: Bool = false) -> Video {
    Video(
      id: id, kind: .broadcast, title: id, description: "", date: ManifestBuilder.date(date),
      state: live ? .live : .ended, streamURL: stream
    )
  }

  private func titles(_ groups: [MonthGroup]) -> [String] { groups.map(\.title) }

  func testAVideoAtElevenThirtyPMLocalOnOctoberThirtyFirstIsGroupedInOctober() {
    let lateOctober = video("late", at: "2026-11-01T04:30:00Z")

    let chicago = MonthGroups.groups(from: [lateOctober], calendar: calendar())
    let utc = MonthGroups.groups(from: [lateOctober], calendar: calendar("UTC"))

    XCTAssertEqual(titles(chicago), ["October 2026"])
    XCTAssertEqual(titles(utc), ["November 2026"])
  }

  func testThreeHundredVideosOneADayLandInTheRightNumberPerMonth() {
    let start = ManifestBuilder.date("2026-12-23T18:00:00Z")
    let videos = (0 ..< 300).map { day in
      Video(
        id: "v\(day)", kind: .broadcast, title: "v\(day)", description: "",
        date: start.addingTimeInterval(-Double(day) * 86400), state: .ended, streamURL: stream
      )
    }

    let groups = MonthGroups.groups(from: videos, calendar: calendar())

    XCTAssertEqual(
      titles(groups),
      [
        "December 2026", "November 2026", "October 2026", "September 2026", "August 2026", "July 2026",
        "June 2026", "May 2026", "April 2026", "March 2026", "February 2026",
      ]
    )
    XCTAssertEqual(groups.map(\.videos.count), [23, 30, 31, 30, 31, 31, 30, 31, 30, 31, 2])
    XCTAssertEqual(groups.reduce(0) { $0 + $1.videos.count }, 300)
    XCTAssertEqual(Set(groups.map(\.id)).count, groups.count, "two groups share an id")
  }

  func testALiveVideoFormsALiveGroupFirstAndNeverJoinsAMonth() {
    let list = [
      video("now", at: "2026-12-23T15:00:00Z", live: true),
      video("december", at: "2026-12-20T18:00:00Z"),
      video("november", at: "2026-11-20T18:00:00Z"),
    ]

    let groups = MonthGroups.groups(from: list, calendar: calendar())

    XCTAssertEqual(titles(groups), ["Live", "December 2026", "November 2026"])
    XCTAssertEqual(groups[0].videos.map(\.id), ["now"])
    XCTAssertEqual(groups[1].videos.map(\.id), ["december"])
    XCTAssertTrue(groups[0].isLive)
    XCTAssertFalse(groups[1].isLive)
  }

  func testSeveralLiveVideosShareOneGroupInTheirGivenOrder() {
    let list = [
      video("b", at: "2026-12-23T16:00:00Z", live: true),
      video("a", at: "2026-12-23T15:00:00Z", live: true),
    ]

    let groups = MonthGroups.groups(from: list, calendar: calendar())

    XCTAssertEqual(groups.count, 1)
    XCTAssertEqual(groups[0].videos.map(\.id), ["b", "a"])
  }

  func testAMonthKeepsItsVideosInTheOrderGivenAndEmptyInputGivesNoGroups() {
    let list = [video("later", at: "2026-12-22T18:00:00Z"), video("earlier", at: "2026-12-02T18:00:00Z")]

    XCTAssertEqual(MonthGroups.groups(from: list, calendar: calendar())[0].videos.map(\.id), ["later", "earlier"])
    XCTAssertEqual(MonthGroups.groups(from: [], calendar: calendar()), [])
  }

  func testSingleHoldsEveryVideoInTheGivenOrderUnderOneNotLiveGroup() {
    let list = [video("now", at: "2026-12-23T15:00:00Z", live: true), video("old", at: "2025-03-02T18:00:00Z")]

    let group = MonthGroups.single(title: "2 videos", videos: list)

    XCTAssertEqual(group.id, "results")
    XCTAssertEqual(group.title, "2 videos")
    XCTAssertFalse(group.isLive)
    XCTAssertEqual(group.videos.map(\.id), ["now", "old"])
  }

  func testDownIntoAShorterRowGoesToItsLastVideo() {
    func group(_ id: String, _ ids: [String]) -> MonthGroup {
      MonthGroup(id: id, title: id, isLive: false, videos: ids.map { video($0, at: "2026-11-01T04:30:00Z") })
    }
    let groups = [group("one", ["a", "b", "c", "d"]), group("two", ["e", "f"])]
    let below = ["a", "b", "c", "d", "f"].map { MonthGroups.nearestBelow($0, in: groups, columns: 3) }
    XCTAssertEqual(below, [nil, "d", "d", nil, nil])
  }
}
