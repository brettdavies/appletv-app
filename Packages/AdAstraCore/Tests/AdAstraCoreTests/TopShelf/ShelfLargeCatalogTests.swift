@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

final class ShelfLargeCatalogTests: XCTestCase {
  typealias Build = ManifestBuilder

  private let time = ManualTime(now: ShelfFixture.now)
  private let fetcher = StubFetcher()

  private func manifest() -> Data {
    let videos = (1 ... 1000).map { number in
      Build.video("v\(number)", [
        "date": ShelfFixture.now.addingTimeInterval(-Double(number) * 3600).formatted(.iso8601),
        "description": String(repeating: "A guest line. ", count: 8),
      ])
    }
    let launches: [[String: Any]] = (1 ... 1000).map { number in
      [
        "id": "l\(number)", "title": "Launch \(number)", "url": "\(Build.serverRoot)/launches/l\(number).json",
        "plannedLiftoffAt": ShelfFixture.now.addingTimeInterval(Double(number) * 7200).formatted(.iso8601),
        "plannedPrecision": "minute",
      ]
    }
    return Build.manifest(videos: videos, launches: launches, top: ["generatedAt": "2026-12-23T17:59:30Z"])
  }

  func testAThousandVideosAndLaunchesGiveTheShelfWithinTheLimit() async throws {
    let data = manifest()
    XCTAssertGreaterThan(data.count, 300_000, "the catalog is smaller than the one it stands for")
    XCTAssertLessThan(data.count, CatalogDecoder.maxBytes)
    fetcher.reply(.file(data))
    let location = try CatalogLocation(address: "\(Build.serverRoot)/catalog.json")
    let loader = ShelfLoader(
      location: location, isDebug: false, fetcher: fetcher, time: time, calendar: NextFixture.calendar(),
      savedFile: FileManager.default.temporaryDirectory.appending(path: "shelf-large.json")
    )
    let clock = ContinuousClock()
    var items: [ShelfItem] = []
    let took = await clock.measure { items = await loader.load() }
    XCTAssertEqual(items.map(\.identifier), ["launch-l1", "video-v1", "video-v2", "video-v3", "video-v4"])
    XCTAssertLessThan(took, .seconds(ShelfLoader.limitSeconds), "reading and planning alone used up the limit")
  }
}
