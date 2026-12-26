import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

enum MomentsData {
  static let launchID = "launch-a"
  static let address = URL(string: "https://catalog.example/v1/launches/launch-a.json")!
  static let liftoffOffset: Double = 2816

  static func catalog(now: Date, launchURL: URL? = address, landingSite: String? = nil) -> Data {
    var launch: [String: Any] = ["id": launchID, "title": "Sample Launch"]
    if let launchURL { launch["url"] = launchURL.absoluteString }
    if let landingSite { launch["landingSite"] = landingSite }
    return json([
      "schemaVersion": 1, "generatedAt": now.formatted(.iso8601), "refreshSeconds": 600, "videos": [],
      "launches": [launch],
    ])
  }

  static func launch(
    now: Date, status: String = "lifted-off", liftoff: Date? = nil, planned: Date? = nil, events: [[String: Any]] = []
  ) -> Data {
    var root: [String: Any] = [
      "schemaVersion": 1, "id": launchID, "generatedAt": now.formatted(.iso8601), "refreshSeconds": 5,
      "status": status, "events": events, "clockCheckedAt": now.formatted(.iso8601),
    ]
    if let liftoff { root["liftoffAt"] = liftoff.formatted(.iso8601) }
    if let planned {
      root["plannedLiftoffAt"] = planned.formatted(.iso8601)
      root["plannedPrecision"] = "minute"
    }
    return json(root)
  }

  static func event(
    _ title: String, at: Int, kind: String = "other", confirmed: Bool = false, outcome: String? = nil
  ) -> [String: Any] {
    var event: [String: Any] = ["kind": kind, "title": title, "at": at]
    if kind == "land-catch" { event["confirmed"] = confirmed }
    if let outcome { event["outcome"] = outcome }
    return event
  }

  static func moments(_ entries: [(String, Int)]) -> Data {
    json(["schemaVersion": 1, "videoId": "sample-3", "moments": entries.map { ["title": $0.0, "at": $0.1] }])
  }

  private static func json(_ object: [String: Any]) -> Data {
    do { return try JSONSerialization.data(withJSONObject: object) } catch { preconditionFailure("\(error)") }
  }
}

extension Video {
  static func flown(
    id: String = "sample-1", live: Bool = false, launch: String? = MomentsData.launchID, seconds: Int = 86400
  ) -> Video {
    Video(
      id: id, kind: .broadcast, title: "Sample Flight", description: "About the flight.",
      date: Date(timeIntervalSince1970: 1_800_000_000), state: live ? .live : .ended,
      streamURL: URL(string: PlaybackManifest.address(id)), durationSeconds: live ? nil : seconds, launchID: launch
    )
  }

  static func listed(momentsURL: URL) -> Video {
    Video(
      id: "sample-3", kind: .postedVideo, title: "A talk", description: "About the talk.",
      date: Date(timeIntervalSince1970: 1_800_000_000), streamURL: URL(string: PlaybackManifest.address("sample-3")),
      durationSeconds: 600, momentsURL: momentsURL
    )
  }
}

@MainActor
struct MomentsRig {
  let fixture: PlayerFixture
  let fetcher: StubFetcher
  let location: CatalogLocation
  let start: Date

  var now: Date { fixture.time.now }
  var liftoff: Date { start.addingTimeInterval(-1000) }
  var places: SavedPlaces { fixture.places }
  var tab: MomentsTabController? { fixture.surface.customInfoViewControllers.first as? MomentsTabController }
  var cards: [String] { tab?.rootView.state.moments.map(\.id) ?? [] }

  static func make(
    video: Video = .flown(), options: WatchOptions = WatchOptions(),
    features: [any PlayerFeature.Type] = [MomentsTab.self], test: XCTestCase
  ) throws -> MomentsRig {
    let fixture = try PlayerFixture.make(video: video, options: options, featureTypes: features, test: test)
    let fetcher = try XCTUnwrap(fixture.services.fetcher as? StubFetcher)
    return try MomentsRig(
      fixture: fixture, fetcher: fetcher, location: CatalogLocation(address: nil), start: fixture.time.now
    )
  }

  func serveCatalog(launchURL: URL? = MomentsData.address, landingSite: String? = nil) {
    serve(MomentsData.catalog(now: now, launchURL: launchURL, landingSite: landingSite), for: CatalogLocation.sampleManifestURL)
  }

  func serveLaunch(_ data: Data) {
    serve(data, for: MomentsData.address)
  }

  func serve(_ data: Data, for url: URL) {
    fetcher.reply(.file(data), for: url)
    fetcher.reply(.file(data), for: location.resolve(url))
  }

  func startCatalog() async {
    fixture.services.catalog.start()
    let ready = await waitUntil { fixture.services.catalog.state.catalog != nil }
    XCTAssertTrue(ready, "the Catalog did not load")
  }

  func tick(_ seconds: Int = 1) async {
    await settle()
    for _ in 0 ..< seconds {
      let armed = fixture.time.pendingSleepers
      await fixture.time.advance(by: 1)
      for _ in 0 ..< 200 where fixture.time.pendingSleepers < armed { await Task.yield() }
    }
    await settle()
  }

  func waitForFile() async {
    let loaded = await waitUntil { fixture.services.launches.launchFile(MomentsData.launchID) != nil }
    XCTAssertTrue(loaded, "the launch file did not load")
  }

  func playPastLaunch() {
    fixture.player.dateOrigin = liftoff.addingTimeInterval(-MomentsData.liftoffOffset)
    fixture.player.duration = 86400
  }

  /// `load` resets the position, so it is set after the model starts.
  func startAndAttach(at position: Double) {
    fixture.startAndAttach()
    fixture.player.position = position
  }

  func install(_ player: GatedPlayer) -> GatedPlayer {
    player.inner.dateOrigin = liftoff.addingTimeInterval(-MomentsData.liftoffOffset)
    player.inner.duration = 86400
    player.inner.position = 100
    player.inner.play()
    fixture.model.swapPlayer(to: player)
    return player
  }

  func moments(events: [LaunchEvent] = []) -> [Moment] {
    let file = LaunchFile(
      id: MomentsData.launchID, generatedAt: start, status: .liftedOff, liftoffAt: liftoff, events: events
    )
    return Moments.list(from: file, liveEdge: nil)
  }

  func openTab(events: [[String: Any]] = []) async throws -> MomentsTabController {
    playPastLaunch()
    serveCatalog()
    serveLaunch(MomentsData.launch(now: now, liftoff: liftoff, events: events))
    await startCatalog()
    startAndAttach(at: 100)
    await tick()
    await waitForFile()
    await tick()
    return try XCTUnwrap(tab, "no Moments tab")
  }
}

@MainActor
final class PolicySpy: PlayerContext {
  private let model: PlayerModel
  private(set) var policies: [PlacePolicy] = []
  private(set) var holds: [Bool] = []

  var video: Video { model.video }
  var player: any PlayerControlling { model.player }
  var services: AppServices { model.services }
  var fromMultiview: Bool { model.fromMultiview }
  var options: WatchOptions { model.options }

  init(_ model: PlayerModel) {
    self.model = model
  }

  func makePlayer() -> any PlayerControlling { model.makePlayer() }
  func swapPlayer(to new: any PlayerControlling) { model.swapPlayer(to: new) }
  func request(_ request: AppRequest) { model.request(request) }
  func feature<F: PlayerFeature>(_ type: F.Type) -> F? { model.feature(type) }

  func holdPlaceSaves(_ held: Bool) {
    holds.append(held)
    model.holdPlaceSaves(held)
  }

  func setPlacePolicy(_ policy: PlacePolicy) {
    policies.append(policy)
    model.setPlacePolicy(policy)
  }
}
