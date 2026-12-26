@testable import AdAstraCore
import XCTest

final class ShelfNextLaunchTests: XCTestCase {
  typealias Shelf = ShelfFixture

  private let clip = Shelf.link("https://data.example.org/v1/shelf/next.m3u8")

  private func next(at planned: String = "2026-12-23T20:02:00Z", precision: PlannedPrecision = .minute) -> LaunchEntry {
    var launch = Shelf.launch("next", at: planned, precision: precision)
    launch.rocket = .falcon9
    launch.countdownClipURL = clip
    return launch
  }

  private func card(in catalog: Catalog) throws -> ShelfItem {
    try XCTUnwrap(Shelf.items(catalog).first { $0.identifier == "launch-next" })
  }

  func testAnEarlierLaunchsPictureIsNamedAndKeptOffTheCards() throws {
    var past = Shelf.past(2)
    past.launches[0].rocket = .starship
    past.launches[1].rocket = .falcon9
    let item = try card(in: Shelf.catalog(past.videos, launches: past.launches + [next()]))
    XCTAssertEqual(item.borrowedImageURL, Shelf.link("\(Shelf.root)/b2-wide.jpg"))
    XCTAssertEqual(item.summary, "Pictured: Title b2, December 21")
    XCTAssertNil(item.imageURL)
  }

  func testTheClipShowsOnlyForALaunchTheAppWouldCountDownTo() throws {
    XCTAssertEqual(try card(in: Shelf.catalog(launches: [next()])).clipURL, clip)
    XCTAssertEqual(try card(in: Shelf.catalog(launches: [next(at: "2026-12-23T18:05:00Z")])).clipURL, clip)
    XCTAssertNil(try card(in: Shelf.catalog(launches: [next(precision: .day)])).clipURL, "only a date")
    XCTAssertNil(try card(in: Shelf.catalog(launches: [next(at: "2026-12-26T18:00:00Z")])).clipURL, "days away")
    XCTAssertNil(try card(in: Shelf.catalog(launches: [next()], generatedSecondsAgo: 10801)).clipURL, "an old list")
  }
}
