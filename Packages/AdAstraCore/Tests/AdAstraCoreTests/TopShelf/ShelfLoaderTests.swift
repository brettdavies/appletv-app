@testable import AdAstraCore
import AdAstraTestSupport
import XCTest

final class ShelfLoaderTests: XCTestCase {
  typealias Build = ManifestBuilder

  private let time = ManualTime(now: ShelfFixture.now)
  private let fetcher = StubFetcher()
  private let savedFile = FileManager.default.temporaryDirectory.appending(path: "shelf-\(UUID().uuidString).json")

  override func tearDown() {
    try? FileManager.default.removeItem(at: savedFile)
    super.tearDown()
  }

  private func location() throws -> CatalogLocation {
    try CatalogLocation(address: "https://data.example.org/v1/catalog.json")
  }

  private func loader() throws -> ShelfLoader {
    try ShelfLoader(
      location: location(), isDebug: false, fetcher: fetcher, time: time, calendar: NextFixture.calendar(),
      savedFile: savedFile
    )
  }

  private func manifest(live: [String] = [], recordings: [String] = []) -> Data {
    Build.manifest(
      videos: live.map { Build.video($0, ["state": "live", "durationSeconds": nil]) } + recordings.map { Build.video($0) },
      top: ["generatedAt": "2026-12-23T17:59:30Z"]
    )
  }

  private func begin() throws -> (task: Task<[ShelfItem], Never>, done: Locked<Bool>) {
    let loader = try loader()
    let done = Locked(false)
    let task = Task {
      let items = await loader.load()
      done.set(true)
      return items
    }
    return (task, done)
  }

  private func waitForTheRequestAndTheLimit() async {
    while fetcher.pendingRequests < 1 || time.pendingSleepers < 1 { await Task.yield() }
  }

  func testAHangingFetchGivesNothingAtThreeSeconds() async throws {
    fetcher.reply(.hang)
    let started = try begin()
    await waitForTheRequestAndTheLimit()
    await time.advance(by: 2.9)
    XCTAssertFalse(started.done.value, "it gave up before three seconds")
    await time.advance(by: 0.1)
    let items = await started.task.value
    XCTAssertEqual(items, [])
    XCTAssertEqual(fetcher.pendingRequests, 0, "the fetch was left running")
  }

  func testAnAnswerJustBeforeThreeSecondsIsUsed() async throws {
    fetcher.reply(.hang)
    let started = try begin()
    await waitForTheRequestAndTheLimit()
    await time.advance(by: 2.9)
    fetcher.answer(.file(manifest(live: ["a"])))
    let items = await started.task.value
    XCTAssertEqual(items.map(\.identifier), ["live-a"])
    XCTAssertEqual(time.pendingSleepers, 0, "the limit timer was left running")
  }

  func testABrokenFileGivesNothing() async throws {
    fetcher.reply(.file(Data("{".utf8)))
    let items = try await loader().load()
    XCTAssertEqual(items, [])
  }

  func testAnErrorGivesNothing() async throws {
    fetcher.reply(.failure(URLError(.notConnectedToInternet)))
    let items = try await loader().load()
    XCTAssertEqual(items, [])
  }

  func testTheLastGoodListStandsInForAFailedOne() async throws {
    fetcher.reply(.file(manifest(live: ["a"], recordings: ["old"])))
    _ = try await loader().load()
    fetcher.reply(.failure(URLError(.timedOut)))
    let soon = try await loader().load()
    XCTAssertEqual(soon.map(\.identifier), ["live-a", "video-old"])
    time.set(now: ShelfFixture.now.addingTimeInterval(3600))
    fetcher.reply(.failure(URLError(.timedOut)))
    let later = try await loader().load()
    XCTAssertEqual(later.map(\.identifier), ["video-old"], "an old list still claimed something is live")
  }

  func testAnEmptyCatalogGivesNothing() async throws {
    fetcher.reply(.file(manifest()))
    let items = try await loader().load()
    XCTAssertEqual(items, [])
  }

  func testItReadsTheManifestAndNothingElse() async throws {
    fetcher.reply(.file(manifest(recordings: ["a"])))
    let items = try await loader().load()
    XCTAssertEqual(items.map(\.identifier), ["video-a"])
    let place = try location()
    XCTAssertEqual(fetcher.requests, [place.resolve(place.manifestURL)])
  }

  func testTheServersDateDecidesWhatIsLiveWhateverTheDevicesClockSays() async throws {
    time.set(now: ShelfFixture.now.addingTimeInterval(3600))
    fetcher.reply(.file(manifest(live: ["a"], recordings: ["old"]), serverDate: ShelfFixture.now))
    let items = try await loader().load()
    XCTAssertEqual(items.map(\.identifier), ["live-a", "video-old"])
    XCTAssertEqual(
      items.first?.expiration, Fixture.date("2026-12-23T17:59:30Z").addingTimeInterval(600 + 3600),
      "expiry must be on the device's own clock"
    )
  }

  func testWithoutAServerDateTheDevicesClockIsUsed() async throws {
    time.set(now: ShelfFixture.now.addingTimeInterval(3600))
    fetcher.reply(.file(manifest(live: ["a"], recordings: ["old"])))
    let items = try await loader().load()
    XCTAssertEqual(items.map(\.identifier), ["video-old"])
  }
}
