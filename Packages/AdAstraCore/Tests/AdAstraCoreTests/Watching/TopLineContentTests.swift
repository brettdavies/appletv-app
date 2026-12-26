@testable import AdAstraCore
import XCTest

final class TopLineContentTests: XCTestCase {
  private typealias Line = TopLineContent

  private let launch = Line.First.nextLaunch(launchID: "L1", text: "Next Launch, today at 2:02 PM", short: "Today at 2:02 PM")
  private let live = Line.First.watchLive(name: "USSF-494 Mission")

  private func video(_ id: String, short: String? = nil) -> Video {
    Video(
      id: id, kind: .broadcast, title: "\(id) Mission", shortTitle: short, description: "",
      date: ManifestBuilder.date("2026-12-23T19:00:00Z"), state: .live
    )
  }

  private func line(_ first: Line.First?, multiview: Bool = true, search: Bool = true) -> Line {
    Line(first: first, hasMultiview: multiview, hasSearch: search)
  }

  func testTheWordsChangeWhileTheLineHasFocus() {
    let calledOff = Line.First.nextLaunch(launchID: "L1", text: "Next Launch, called off", short: "Launch called off")
    for (current, wanted) in [(launch, calledOff), (launch, live), (live, launch)] {
      XCTAssertEqual(Line.next(current: line(current), wanted: line(wanted), focused: .first).first, wanted)
    }
  }

  func testTheButtonWithFocusStaysAndGoesOnceFocusHasLeftIt() {
    let nothing = line(nil, multiview: false, search: false)
    XCTAssertEqual(Line.next(current: line(live), wanted: nothing, focused: .first).first, live)
    XCTAssertNil(Line.next(current: line(live), wanted: nothing, focused: .search).first)
    XCTAssertTrue(Line.next(current: line(live), wanted: nothing, focused: .search).hasSearch)

    let withoutMultiview = line(live, multiview: false)
    XCTAssertTrue(Line.next(current: line(live), wanted: withoutMultiview, focused: .multiview).hasMultiview)
    XCTAssertFalse(Line.next(current: line(live), wanted: withoutMultiview, focused: .first).hasMultiview)
  }

  func testNoButtonComesInFrontOfTheOthersUntilFocusLeaves() {
    let current = line(nil)
    XCTAssertEqual(Line.next(current: current, wanted: line(live, multiview: false), focused: .search), current)
    XCTAssertEqual(Line.next(current: current, wanted: line(live), focused: nil), line(live))
  }

  func testMultiviewLeavesWhileWatchLiveOpensTheSamePictures() {
    func hasMultiview(_ count: Int, arrangement: Bool = false) -> Bool {
      GalleryRules.topLine(
        live: (0 ..< count).map { video("v\($0)") }, nextLaunch: nil, hasVideos: true, hasArrangement: arrangement
      ).hasMultiview
    }
    XCTAssertEqual((0 ... 3).map { hasMultiview($0) }, [true, true, false, true])
    XCTAssertTrue(hasMultiview(2, arrangement: true))
  }

  func testWatchLiveNamesTheBroadcastOrCountsTwoOrMore() {
    let one = GalleryRules.topLine(live: [video("USSF-494", short: "USSF-494")], nextLaunch: nil, hasVideos: true)
    XCTAssertEqual(one.first?.label, "Watch Live, USSF-494")
    let long = GalleryRules.topLine(live: [video("USSF-494")], nextLaunch: nil, hasVideos: true)
    XCTAssertEqual(long.first?.label, "Watch Live, USSF-494 Mission")
    let two = GalleryRules.topLine(live: [video("a"), video("b")], nextLaunch: nil, hasVideos: true)
    XCTAssertEqual(two.first?.label, "Watch Live, 2 broadcasts")
    let five = GalleryRules.topLine(live: (1 ... 5).map { video("v\($0)") }, nextLaunch: nil, hasVideos: true)
    XCTAssertEqual(five.first?.label, "Watch Live, 5 broadcasts")
  }

  func testSomethingLiveOutranksTheNextLaunchAndNeitherLeavesMultiviewFirst() {
    XCTAssertEqual(GalleryRules.topLine(live: [video("a")], nextLaunch: launch, hasVideos: true).first, .watchLive(name: "a Mission"))
    XCTAssertEqual(GalleryRules.topLine(live: [], nextLaunch: launch, hasVideos: true).first, launch)
    XCTAssertEqual(GalleryRules.topLine(live: [], nextLaunch: launch, hasVideos: true).first?.label, "Next Launch, today at 2:02 PM")
    XCTAssertNil(GalleryRules.topLine(live: [], nextLaunch: nil, hasVideos: true).first)
    XCTAssertTrue(GalleryRules.topLine(live: [], nextLaunch: nil, hasVideos: true).hasMultiview)
    XCTAssertFalse(GalleryRules.topLine(live: [], nextLaunch: nil, hasVideos: false).hasMultiview)
  }
}
