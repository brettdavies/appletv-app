@testable import AdAstraCore
import XCTest

final class TileLayoutHintTests: XCTestCase {
  private let strips: [Double] = [34, 47, 60]
  private let canvas = TileRect(x: 0, y: 0, width: 1920, height: 1080)

  private func narrowedTitles(_ count: Int, strip: Double, mode: TogetherMode?) -> [TileRect] {
    TileLayout.frames(forPictures: count, strip: strip).enumerated().map { index, frame in
      let insets = TogetherRules.titleInsets(forPicture: index, ofPictures: count, mode: mode, usesTerms: true)
      let title = frame.title
      return TileRect(
        x: title.x + insets.leading, y: title.y, width: title.width - insets.leading - insets.trailing, height: title.height
      )
    }
  }

  private func clock(_ count: Int, strip: Double, mode: TogetherMode?) -> TileRect? {
    mode.map { TogetherRules.clockFrame(forPictures: count, strip: strip, mode: $0, usesTerms: true) }
  }

  func testFourSitsBetweenTheLowerTitlesInTheirOwnLineWith440FreeWhetherOrNotAClockIsOn() {
    for strip in strips {
      let frames = TileLayout.frames(forPictures: 4, strip: strip)
      for mode: TogetherMode? in [nil, .launch] {
        let place = TileLayout.hint(forPictures: 4, strip: strip)
        let titles = narrowedTitles(4, strip: strip, mode: mode)
        XCTAssertEqual(place.y, frames[2].title.y, "strip \(strip)")
        XCTAssertEqual(place.height, strip)
        XCTAssertEqual(place.width, 440, "strip \(strip), mode \(String(describing: mode))")
        XCTAssertEqual(place.x + place.width / 2, 960, accuracy: 1e-9)
        XCTAssertEqual(place.x, titles[2].maxX, accuracy: 1e-9, "the place starts where the left title ends")
        XCTAssertEqual(place.maxX, titles[3].minX, accuracy: 1e-9, "the place ends where the right title starts")
      }
    }
  }

  func testTwoAndThreeKeepARoomOf440AndWidenTo680OnceTheTitleLineIsTallerThan37() {
    for count in 2 ... 3 {
      XCTAssertEqual(TileLayout.hint(forPictures: count, strip: 34).width, 440)
      XCTAssertEqual(TileLayout.hint(forPictures: count, strip: 37).width, 440)
      for strip in [38.0, 47, 60] {
        let place = TileLayout.hint(forPictures: count, strip: strip)
        XCTAssertEqual(place.width, 680, "\(count) pictures, strip \(strip)")
        XCTAssertEqual(place.x + place.width / 2, 960, accuracy: 1e-9)
      }
    }
  }

  func testOnlyFourSplitsAndOnlyOnceTheTitleLineIsTallerThan37() {
    for count in 1 ... 3 {
      for strip in strips { XCTAssertFalse(TileLayout.splitsHint(forPictures: count, strip: strip), "\(count) pictures") }
    }
    XCTAssertFalse(TileLayout.splitsHint(forPictures: 4, strip: 34))
    XCTAssertFalse(TileLayout.splitsHint(forPictures: 4, strip: 37))
    XCTAssertTrue(TileLayout.splitsHint(forPictures: 4, strip: 38))
    XCTAssertTrue(TileLayout.splitsHint(forPictures: 4, strip: 60))
  }

  func testASplitPutsFullScreenBetweenTheRowsCenteredOrAtTheLeftEdgeWhenTheMoreLineIsInUse() throws {
    for strip in [47.0, 60] {
      let frames = TileLayout.frames(forPictures: 4, strip: strip)
      let free = try XCTUnwrap(TileLayout.fullScreenHint(forPictures: 4, strip: strip, moreLineInUse: false))
      let beside = try XCTUnwrap(TileLayout.fullScreenHint(forPictures: 4, strip: strip, moreLineInUse: true))
      XCTAssertEqual(free.x + free.width / 2, 960, accuracy: 1e-9)
      XCTAssertEqual(beside.x, frames[2].picture.x, accuracy: 1e-9, "starts at the left picture's edge")
      let line = TileLayout.moreLine(forPictures: 4, strip: strip)
      XCTAssertEqual(free.y + free.height / 2, line.y + line.height / 2, accuracy: 1e-9, "it sits on the more line's row")
      XCTAssertEqual(beside.y, free.y)
      XCTAssertLessThan(beside.x + 400, line.x, "strip \(strip): Full Screen runs into the more line")
      let others = frames.flatMap { [$0.outline, $0.title] } + narrowedTitles(4, strip: strip, mode: nil)
      for place in [free, beside] {
        for other in others { XCTAssertFalse(place.intersects(other), "strip \(strip): \(place) touches \(other)") }
        XCTAssertTrue(canvas.contains(place))
      }
    }
  }

  func testNoSplitMeansNoSeparateFullScreenPlace() {
    for count in 1 ... 4 {
      for strip in strips where !TileLayout.splitsHint(forPictures: count, strip: strip) {
        XCTAssertNil(TileLayout.fullScreenHint(forPictures: count, strip: strip, moreLineInUse: false))
      }
    }
  }

  func testTwoThreeAndFourTouchNoTitleClockOrOtherLineAtThreeTextSizes() {
    let modes: [TogetherMode?] = [nil, .launch, .land(.booster)]
    for count in 2 ... 4 {
      for strip in strips {
        for mode in modes {
          for moreLine in [false, true] where moreLine ? mode == nil : true {
            let line = moreLine ? TileLayout.moreLine(forPictures: count, strip: strip) : nil
            let clock = clock(count, strip: strip, mode: mode)
            let avoid = [line, clock].compactMap(\.self)
            let place = TileLayout.hint(forPictures: count, strip: strip, avoiding: avoid)
            let label = "\(count) pictures, strip \(strip), mode \(String(describing: mode)), more line \(moreLine)"
            let others =
              TileLayout.frames(forPictures: count, strip: strip).map(\.outline)
                + narrowedTitles(count, strip: strip, mode: mode) + avoid
            for other in others { XCTAssertFalse(place.intersects(other), "\(label) touches \(other)") }
            XCTAssertTrue(canvas.contains(place), "\(label) leaves the screen: \(place)")
          }
        }
      }
    }
  }

  func testAMoreLineBelowThreePicturesPushesTheHintSixUnderItOnlyWhenItWouldTouch() {
    let normal = TileLayout.moreLine(forPictures: 3, strip: 34)
    XCTAssertEqual(TileLayout.hint(forPictures: 3, strip: 34, avoiding: [normal]).y, 984, "it would not touch at 34")
    let large = TileLayout.moreLine(forPictures: 3, strip: 60)
    let moved = TileLayout.hint(forPictures: 3, strip: 60, avoiding: [large])
    XCTAssertEqual(moved.y, large.maxY + 6)
  }
}
