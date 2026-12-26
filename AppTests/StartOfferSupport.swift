import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

extension Video {
  static func postedFlight() -> Video {
    Video(
      id: "sample-1", kind: .postedVideo, title: "Sample Flight", description: "About the flight.",
      date: Date(timeIntervalSince1970: 1_800_000_000), streamURL: URL(string: PlaybackManifest.address("sample-1")),
      durationSeconds: 86400, launchID: MomentsData.launchID
    )
  }
}

extension ManualTime {
  /// Moves the clock and waits until the model's tick task has asked for its next second, so the next step starts from a settled model.
  func advanceAndWait(by seconds: Double) async {
    let armed = pendingSleepers
    await advance(by: seconds)
    _ = await waitUntil { pendingSleepers >= armed }
    await settle()
  }
}

@MainActor
struct StartOfferRig {
  static let landing = ShortVersionRig.landing
  static let defaultFeatures: [any PlayerFeature.Type] = [ShortVersion.self, StartOffer.self, LiveOffer.self]

  let moments: MomentsRig
  let file: Data
  let heard: Announced
  let standing: Int

  var fixture: PlayerFixture { moments.fixture }
  var model: PlayerModel { fixture.model }
  var player: FakePlayer { fixture.player }
  var time: ManualTime { fixture.time }
  var contextual: [String] { fixture.surface.contextualActions.map(\.title) }
  var requests: [AppRequest] { fixture.requests.requests }

  /// `fileArrives: false` leaves the launch file unanswered until `deliverFile()`; `dated: false` gives a live video no date until `player.dateOrigin` is set; `firstFrame: false` leaves the first picture unsent.
  static func make(
    video: Video = .flown(seconds: 3600), options: WatchOptions = WatchOptions(), place: Double? = nil,
    events: [[String: Any]] = [landing], features: [any PlayerFeature.Type] = defaultFeatures,
    fileArrives: Bool = true, dated: Bool = true, firstFrame: Bool = true, otherIs state: String? = nil, test: XCTestCase
  ) async throws -> StartOfferRig {
    let moments = try MomentsRig.make(video: video, options: options, features: features, test: test)
    let player = moments.fixture.player
    if video.isLive {
      player.seekableRange = 0 ... 2000
      if dated { player.dateOrigin = moments.start.addingTimeInterval(-1990) }
    } else {
      moments.playPastLaunch()
    }
    if let place { moments.places.save(place, for: video.id) }
    moments.serve(catalog(now: moments.now, otherIs: state), for: CatalogLocation.sampleManifestURL)
    let liftoff = video.isLive ? moments.start.addingTimeInterval(-1500) : moments.liftoff
    let file = MomentsData.launch(now: moments.now, liftoff: liftoff, events: events)
    if fileArrives {
      moments.serveLaunch(file)
    } else {
      moments.fetcher.reply(.hang, for: MomentsData.address)
      moments.fetcher.reply(.hang, for: moments.location.resolve(MomentsData.address))
    }
    await moments.startCatalog()
    let announced = Announced()
    LiveOfferPresenter.announce = { announced.words.append($0) }
    test.addTeardownBlock { @MainActor in LiveOfferPresenter.announce = { Announcer.post($0) } }
    moments.fixture.startAndAttach()
    player.position = video.isLive ? 1990 : 100
    if firstFrame { player.send(.firstFrame) }
    if fileArrives, features.contains(where: { $0 == ShortVersion.self }) { await moments.waitForFile() }
    await settle()
    return StartOfferRig(moments: moments, file: file, heard: announced, standing: moments.fixture.time.pendingSleepers)
  }

  /// A catalog holding the launch and, when `state` is given, a second broadcast in that state.
  static func catalog(now: Date, otherIs state: String?) -> Data {
    let stamp = now.formatted(.iso8601)
    var videos: [[String: Any]] = []
    if let state {
      videos.append([
        "id": "other", "kind": "broadcast", "title": "Other Flight", "description": "About it.", "date": stamp,
        "streamUrl": PlaybackManifest.address("other"), "state": state,
      ])
    }
    let launch: [String: Any] = ["id": MomentsData.launchID, "title": "Sample Launch", "url": MomentsData.address.absoluteString]
    let root: [String: Any] = [
      "schemaVersion": 1, "generatedAt": stamp, "refreshSeconds": 600, "videos": videos, "launches": [launch],
    ]
    do { return try JSONSerialization.data(withJSONObject: root) } catch { preconditionFailure("\(error)") }
  }

  func publishOther(_ state: String) async {
    moments.serve(Self.catalog(now: moments.now, otherIs: state), for: CatalogLocation.sampleManifestURL)
    await fixture.services.catalog.refresh()
    await settle()
  }

  func tick(_ seconds: Int = 1) async { await moments.tick(seconds) }

  func deliverFile() async {
    moments.fetcher.answer(.file(file))
    await moments.waitForFile()
  }

  func playing() async {
    player.send(.state(.playing))
    await settle()
  }

  /// A fade is a clock sleep the reel registers beyond the model's own, so it ends when none is left.
  func finishFades() async {
    for _ in 0 ..< 200 {
      await settle()
      guard time.pendingSleepers > standing else { break }
      await time.advance(by: ReelPlayer.fadeSeconds)
    }
  }

  func press(_ title: String) async throws {
    let action = try XCTUnwrap(fixture.surface.contextualActions.first { $0.title == title }, "no \(title) button")
    action.performWithSender(nil, target: nil)
    await finishFades()
  }

  func choose(_ title: String) async throws {
    let action = try XCTUnwrap(fixture.surface.infoViewActions?.first { $0.title == title }, "no \(title) in the panel")
    action.performWithSender(nil, target: nil)
    await finishFades()
  }
}
