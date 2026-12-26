import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class VideoLinkTests: XCTestCase {
  typealias Feed = ManifestFeed

  private func openApp(_ videos: [[String: Any]], filters: VideoFilters? = nil) async throws -> AppFixture {
    let fixture = try AppFixture(test: self)
    if let filters { fixture.model.services.preferences.filters = filters }
    fixture.serve(Feed.data(videos))
    fixture.model.start()
    let ok = await waitUntil { fixture.catalogIsFresh && fixture.model.screen.name != "opening" }
    XCTAssertTrue(ok)
    fixture.model.handle(.settings)
    return fixture
  }

  private func follow(_ link: String, in fixture: AppFixture) async throws {
    try fixture.model.handle(url: XCTUnwrap(URL(string: link)))
    await settle()
  }

  private func galleryFocus(_ fixture: AppFixture) -> GalleryFocus? {
    if case let .gallery(focus) = fixture.model.screen { focus } else { nil }
  }

  private func allVideosFocus(_ fixture: AppFixture) -> String? {
    if case let .allVideos(focus) = fixture.model.screen { focus } else { nil }
  }

  func testAVideoLinkOpensTheGalleryOnThatVideoAndStartsNothing() async throws {
    let fixture = try await openApp(
      [Feed.live("now"), Feed.video("old"), Feed.video("clip", kind: "posted-video")],
      filters: VideoFilters(showsBroadcasts: true, showsVideos: true)
    )
    let opened = fixture.bin.players.count
    for id in ["old", "clip", "now"] {
      fixture.model.handle(.settings)
      try await follow("adastratv://video/\(id)", in: fixture)
      XCTAssertEqual(galleryFocus(fixture), .video(id), id)
      XCTAssertEqual(fixture.bin.players.count, opened, "\(id) started a video")
      XCTAssertNil(fixture.model.openingStill, id)
    }
  }

  func testAVideoTheGalleryDoesNotShowOpensAllVideosOnIt() async throws {
    let videos = (1 ... 25).map { Feed.video("v\($0)", minutesAgo: Double(60 + $0)) }
    let fixture = try await openApp(videos)
    try await follow("adastratv://video/v25", in: fixture)
    XCTAssertEqual(allVideosFocus(fixture), "v25")
    try await follow("adastratv://video/v20", in: fixture)
    XCTAssertEqual(galleryFocus(fixture), .video("v20"), "the last video of the row is in the row")
    XCTAssertTrue(fixture.bin.players.isEmpty)
  }

  func testAVideoTheViewersFiltersHideOpensAllVideosWithoutNamingIt() async throws {
    let fixture = try await openApp(
      [Feed.video("old"), Feed.video("clip", kind: "posted-video")],
      filters: VideoFilters(showsBroadcasts: false, showsVideos: true)
    )
    try await follow("adastratv://video/old", in: fixture)
    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertNil(allVideosFocus(fixture), "a video the filters hide was named")
    try await follow("adastratv://video/clip", in: fixture)
    XCTAssertEqual(galleryFocus(fixture), .video("clip"))
  }

  func testANewInstallListsNoPostedVideoAndALinkToOneOpensAllVideosWithoutNamingIt() async throws {
    let fixture = try await openApp([Feed.video("old"), Feed.video("clip", kind: "posted-video")])
    let services = fixture.model.services
    XCTAssertEqual(services.galleryRow(at: services.time.now).map(\.id), ["old"])
    try await follow("adastratv://video/clip", in: fixture)
    XCTAssertEqual(fixture.model.screen.name, "allVideos")
    XCTAssertNil(allVideosFocus(fixture), "a video the first choice hides was named")
    XCTAssertTrue(fixture.bin.players.isEmpty)
  }

  func testAnUnknownRemovedOrUnplayableVideoOpensNothing() async throws {
    for id in ["missing", "gone", "later"] {
      let fixture = try await openApp(
        [Feed.live("now"), Feed.video("gone", stream: false), Feed.video("later", state: "upcoming")]
      )
      let opened = fixture.bin.players.count
      try await follow("adastratv://video/\(id)", in: fixture)
      XCTAssertEqual(fixture.model.screen.name, "settings", id)
      XCTAssertEqual(fixture.bin.players.count, opened, id)
    }
  }

  func testAskingForTheScreenAlreadyShownBuildsItAgain() async throws {
    let fixture = try await openApp([Feed.video("old"), Feed.video("older", minutesAgo: 90)])
    try await follow("adastratv://video/old", in: fixture)
    let first = fixture.model.screenNumber
    try await follow("adastratv://video/old", in: fixture)
    XCTAssertNotEqual(fixture.model.screenNumber, first, "the same link left the shown screen as it was")
    XCTAssertEqual(galleryFocus(fixture), .video("old"))
  }

  func testAVideoLinkLandedFromASavedCopyIsNotFollowedByTheOpeningRules() async throws {
    let fixture = try AppFixture(saved: Feed.data([Feed.video("old")], generatedAt: "2026-12-23T19:59:00Z"), test: self)
    try await fixture.startHanging(sleepers: 3)
    try await follow("adastratv://video/old", in: fixture)
    await fixture.advance(by: 3)
    var ok = await waitUntil { self.galleryFocus(fixture) == .video("old") }
    XCTAssertTrue(ok, "the link did not land on the saved copy")
    fixture.answer(Feed.data([Feed.live("now"), Feed.video("old")]))
    ok = await waitUntil { fixture.catalogIsFresh }
    XCTAssertTrue(ok)
    await settle()
    XCTAssertEqual(fixture.model.screen.name, "gallery", "the fresh copy moved the viewer on to live")
    XCTAssertTrue(fixture.bin.players.isEmpty)
  }
}
