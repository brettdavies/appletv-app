@testable import AdAstraCore
import XCTest

final class LaunchDateTextTests: XCTestCase {
  private func next(planned: String, precision: PlannedPrecision = .minute, movedFrom old: String? = nil) -> NextLaunch {
    func entry(_ at: String) -> LaunchEntry {
      LaunchEntry(id: "a", title: "A", plannedLiftoffAt: Fixture.date(at), plannedPrecision: precision)
    }
    var next = NextLaunch()
    let now = Fixture.date("2026-01-01T00:00:00Z")
    let catalog = { (at: String) in Catalog(generatedAt: now, refreshSeconds: 60, videos: [], launches: [entry(at)]) }
    if let old { next.update(catalog: catalog(old), file: nil, now: now, calendar: NextFixture.calendar()) }
    next.update(catalog: catalog(planned), file: nil, now: now, calendar: NextFixture.calendar())
    return next
  }

  func testToday() {
    let chicago = NextFixture.calendar()
    let launch = next(planned: "2026-12-23T20:02:00Z")
    XCTAssertEqual(launch.buttonText(now: NextFixture.now, calendar: chicago), "Next Launch, today at 2:02 PM")
    XCTAssertEqual(launch.plannedLine(now: NextFixture.now, calendar: chicago), "Planned for today at 2:02 PM")
  }

  func testTheShortButtonHasTheTimeWithoutNextLaunch() {
    func short(_ next: NextLaunch) -> String? {
      next.buttonText(now: NextFixture.now, calendar: NextFixture.calendar(), isShort: true)
    }
    XCTAssertEqual(short(next(planned: "2026-12-23T20:02:00Z")), "Today at 2:02 PM")
    XCTAssertEqual(short(next(planned: "2026-12-27T15:20:00Z")), "December 27, 9:20 AM")
    for (status, words) in [(LaunchStatus.holding, "Launch on hold"), (.scrubbed, "Launch called off")] {
      var file = NextFixture.scheduled(ahead: 600)
      file.status = status
      XCTAssertEqual(short(NextFixture.tracking([NextFixture.entry("a", ahead: 600)], file: file)), words)
    }
  }

  func testALaunchOnHoldOrCalledOffGivesNoTime() {
    for (status, words) in [(LaunchStatus.holding, "Next Launch, on hold"), (.scrubbed, "Next Launch, called off")] {
      var file = NextFixture.scheduled(ahead: 600)
      let next = NextFixture.tracking([NextFixture.entry("a", ahead: 600)], file: file)
      XCTAssertEqual(next.buttonText(now: NextFixture.now, calendar: NextFixture.calendar()), "Next Launch, today at 12:10 PM")
      file.status = status
      var changed = next
      changed.update(
        catalog: NextFixture.catalog([NextFixture.entry("a", ahead: 600)]), file: file, now: NextFixture.now,
        calendar: NextFixture.calendar()
      )
      XCTAssertEqual(changed.buttonText(now: NextFixture.now, calendar: NextFixture.calendar()), words)
      guard status == .scrubbed else { continue }
      let terms = changed.buttonText(now: NextFixture.now, calendar: NextFixture.calendar(), words: LaunchWords(usesTerms: true))
      XCTAssertEqual(terms, "Next Launch, scrubbed")
    }
  }

  func testAnotherDayUsesTheDateWithTheMockupsWording() {
    let chicago = NextFixture.calendar()
    let launch = next(planned: "2026-12-27T15:20:00Z")
    XCTAssertEqual(launch.buttonText(now: NextFixture.now, calendar: chicago), "Next Launch, December 27, 9:20 AM")
    XCTAssertEqual(launch.plannedLine(now: NextFixture.now, calendar: chicago), "Planned for December 27 at 9:20 AM")
  }

  func testADayOnlyDateFollowsTheViewersTimeZone() {
    let launch = next(planned: "2026-12-28T01:48:00Z", precision: .day)
    XCTAssertEqual(launch.buttonText(now: NextFixture.now, calendar: NextFixture.calendar("America/Chicago")), "Next Launch, December 27")
    XCTAssertEqual(launch.buttonText(now: NextFixture.now, calendar: NextFixture.calendar("Asia/Tokyo")), "Next Launch, December 28")
    XCTAssertEqual(LaunchDateText.day(Fixture.date("2026-12-28T01:48:00Z"), calendar: NextFixture.calendar("Asia/Tokyo")), "December 28")
  }

  func testTodayChangesAtMidnightInTheViewersZone() {
    let launch = next(planned: "2026-12-23T20:02:00Z")
    let before = Fixture.date("2026-12-23T05:59:59Z")
    let after = Fixture.date("2026-12-23T06:00:00Z")
    XCTAssertEqual(launch.buttonText(now: before, calendar: NextFixture.calendar()), "Next Launch, December 23, 2:02 PM")
    XCTAssertEqual(launch.buttonText(now: after, calendar: NextFixture.calendar()), "Next Launch, today at 2:02 PM")
  }

  func testTodayFollowsAChangeOfZone() {
    let launch = next(planned: "2026-12-23T14:02:00Z")
    let now = Fixture.date("2026-12-23T00:00:00Z")
    XCTAssertEqual(launch.buttonText(now: now, calendar: NextFixture.calendar("Asia/Tokyo")), "Next Launch, today at 11:02 PM")
    XCTAssertEqual(launch.buttonText(now: now, calendar: NextFixture.calendar("America/Chicago")), "Next Launch, December 23, 8:02 AM")
  }

  func testALaunchAfterAClockChangeShowsLocalTimeThen() {
    let launch = next(planned: "2026-03-10T19:02:00Z")
    let now = Fixture.date("2026-03-07T21:00:00Z")
    XCTAssertEqual(launch.plannedLine(now: now, calendar: NextFixture.calendar()), "Planned for March 10 at 2:02 PM")
  }

  func testASlipSaysWhatItMovedFrom() {
    let chicago = NextFixture.calendar()
    let sameDay = next(planned: "2026-12-23T20:32:00Z", movedFrom: "2026-12-23T20:02:00Z")
    XCTAssertEqual(sameDay.plannedLine(now: NextFixture.now, calendar: chicago), "Planned for today at 2:32 PM, moved from 2:02 PM")
    let otherDay = next(planned: "2026-12-24T20:02:00Z", movedFrom: "2026-12-23T20:02:00Z")
    XCTAssertEqual(
      otherDay.plannedLine(now: NextFixture.now, calendar: chicago), "Planned for December 24 at 2:02 PM, moved from today at 2:02 PM"
    )
  }

  func testTheTimeFollowsTheCalendarsLocale() {
    var german = NextFixture.calendar()
    german.locale = Locale(identifier: "de_DE")
    XCTAssertEqual(LaunchDateText.time(Fixture.date("2026-12-23T20:02:00Z"), calendar: german), "14:02")
  }
}
