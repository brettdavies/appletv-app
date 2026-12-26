import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class LandTogetherPageTests: XCTestCase {
  private static let landings = [
    "a": ["Booster Catch", "Ship Catch"], "b": ["Booster Landing"], "c": ["Booster Landing"], "d": ["Ship Splashdown"],
  ]

  private func makeRig(
    _ ids: [String] = ["a", "b", "c", "d"], landings: [String: [String]] = LandTogetherPageTests.landings,
    bare: Set<String> = []
  ) throws -> TogetherPageRig {
    let rig = try TogetherPageRig(ids: ids, landings: landings, test: self)
    try rig.serveFiles(bare: bare)
    return rig
  }

  private func page(_ rig: TogetherPageRig) -> LaunchPage {
    rig.services.togetherPage(
      rig.together.choice, mode: rig.together.mode, at: rig.services.time.now, calendar: .autoupdatingCurrent
    )
  }

  private func plan(_ rig: TogetherPageRig) throws -> TogetherPlan { try XCTUnwrap(rig.model.togetherPlan) }

  private func cardNames(_ rig: TogetherPageRig) async -> [String] {
    rig.model.start()
    let ready = await waitUntil { rig.model.screen.name == "gallery" }
    XCTAssertTrue(ready)
    let cards = GalleryCards.shown(
      hasStills: true, isDimmed: false, offersTogether: rig.services.offersTogether,
      offersLanding: rig.services.offersLanding
    )
    return cards.map(\.name)
  }

  func testWithTwoLaunchesThatShareAKindTheGalleryHasThreeCards() async throws {
    let names = try await cardNames(makeRig())
    XCTAssertEqual(names, ["Launch Together", "Land Together", "All Videos"])
  }

  func testOneBoosterAndOneShipShareNothingSoTheLandCardIsMissing() async throws {
    let names = try await cardNames(makeRig(["a", "b"], landings: ["a": ["Booster Catch"], "b": ["Ship Catch"]]))
    XCTAssertEqual(names, ["Launch Together", "All Videos"])
  }

  func testTheCardOpensBoostersAndBackReturnsToTheCard() async throws {
    let rig = try makeRig()
    await rig.openLandPage()

    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.together.mode, .land(.booster))
    XCTAssertEqual(try plan(rig).mode, .land(.booster))
    XCTAssertEqual(page(rig).videos.map(\.id), ["a", "b", "c"])
    rig.model.leaveTogetherPage()

    guard case let .gallery(focus) = rig.model.screen else { return XCTFail("not on the gallery") }
    XCTAssertEqual(focus, .landTogether)
    XCTAssertNil(rig.model.together, "the choices outlived the page")
  }

  func testLaunchTogetherStillOpensItsOwnPageAndBackReturnsToItsCard() async throws {
    let rig = try makeRig()
    await rig.openPage()
    XCTAssertEqual(rig.together.mode, .launch)
    XCTAssertEqual(try plan(rig).mode, .launch)
    XCTAssertEqual(page(rig).videos.count, 4)
    rig.model.leaveTogetherPage()
    guard case let .gallery(focus) = rig.model.screen else { return XCTFail("not on the gallery") }
    XCTAssertEqual(focus, .launchTogether)
  }

  func testAPageOfTheOtherModeIsNotReused() async throws {
    let rig = try makeRig()
    await rig.openLandPage()
    rig.choose(["a", "b"])

    rig.model.handle(.launchTogether)

    XCTAssertEqual(rig.together.mode, .launch)
    XCTAssertEqual(rig.together.choices.ids, [])
    rig.model.handle(.landTogether)
    XCTAssertEqual(rig.together.mode, .land(.booster))
  }

  func testChangingTheKindKeepsLaunchesWithTheOtherKindAndTakesOutTheRest() async throws {
    let rig = try makeRig()
    await rig.openLandPage()
    rig.choose(["a", "b", "c"])
    let catalog = rig.services.catalog.state.catalog

    rig.together.change(to: .ship, in: catalog)

    XCTAssertEqual(rig.together.mode, .land(.ship))
    XCTAssertEqual(rig.together.choices.ids, ["a"])
    XCTAssertEqual(page(rig).videos.map(\.id), ["a", "d"])
    rig.together.change(to: .booster, in: catalog)
    XCTAssertEqual(rig.together.choices.ids, ["a"], "a has both kinds")
  }

  func testTheReadyMadePairFollowsTheKind() async throws {
    let rig = try makeRig()
    await rig.openLandPage()
    XCTAssertEqual(try plan(rig).pair.map(\.id), ["a", "b"])
    rig.together.change(to: .ship, in: rig.services.catalog.state.catalog)
    XCTAssertEqual(try plan(rig).pair.map(\.id), ["a", "d"])
    XCTAssertEqual(try plan(rig).start.map(\.id), ["a", "d"])
  }

  func testWithBoostersMissingShipsAreAtRestAndThereIsNoKindMenu() async throws {
    let rig = try makeRig(landings: ["a": ["Ship Catch"], "b": ["Ship Catch"], "c": ["Ship Catch"]])
    await rig.openLandPage()

    XCTAssertEqual(page(rig).kind, .ship)
    XCTAssertFalse(page(rig).showsKindMenu)
    XCTAssertEqual(try plan(rig).mode, .land(.ship))
    XCTAssertFalse(LaunchMenus.shownIDs(on: page(rig)).contains(LaunchMenus.kindID))
  }

  func testTheKindMenuComesFirstWhileBothKindsHaveALaunch() async throws {
    let rig = try makeRig()
    await rig.openLandPage()
    XCTAssertEqual(LaunchMenus.shownIDs(on: page(rig)).first, LaunchMenus.kindID)
    rig.together.change(to: .ship, in: rig.services.catalog.state.catalog)
    XCTAssertEqual(LaunchMenus.shownIDs(on: page(rig)).first, LaunchMenus.kindID)
    XCTAssertFalse(LaunchMenus.shownIDs(on: page(rig)).contains(LaunchMenus.rocketID), "ships leave no rocket menu")
    XCTAssertFalse(LaunchMenus.shownIDs(on: page(rig)).contains(LaunchMenus.siteID), "ships leave no site menu")
  }

  func testStartOpensThePicturesInTheKindOfThePageNotTheOneMultiviewWouldPick() async throws {
    let rig = try makeRig()
    await rig.openLandPage()
    rig.together.change(to: .ship, in: rig.services.catalog.state.catalog)
    rig.choose(["a", "d"])
    await rig.sync()
    let multiview = try await rig.start()
    rig.giveDates(to: ["a", "d"])

    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    XCTAssertEqual(multiview.together.mode, .land(.ship), "a has both kinds, and Multiview would pick boosters")
    rig.assertLinedUpOnLanding(["a", "d"], kind: .ship)
  }

  func testStartOnBoostersLinesUpOnTheBoosterLanding() async throws {
    let rig = try makeRig()
    let multiview = try await rig.opened(land: ["a", "b"])
    rig.giveDates(to: ["a", "b"])

    await rig.walk(1)

    XCTAssertTrue(multiview.together.isOn)
    XCTAssertEqual(multiview.together.mode, .land(.booster))
    rig.assertLinedUpOnLanding(["a", "b"], kind: .booster)
  }

  func testAFileWithNoSuchLandingCountsAsAMissingFile() async throws {
    let rig = try makeRig(["a", "b", "c"], landings: ["a": ["Booster Catch"], "b": ["Booster Catch"], "c": ["Booster Catch"]], bare: ["c"])
    let multiview = try await rig.opened(land: ["a", "b", "c"])
    rig.giveDates(to: ["a", "b", "c"])

    await rig.walk(9)
    XCTAssertFalse(multiview.together.isOn)
    XCTAssertTrue(rig.fake("a").starts.isEmpty, "a picture started before ten seconds")
    await rig.walkUntilStarted(multiview)

    XCTAssertTrue(multiview.together.isOn)
    rig.assertLinedUpOnLanding(["a", "b"], kind: .booster)
    XCTAssertTrue(rig.fake("c").starts.isEmpty)
    XCTAssertEqual(multiview.tile("c")?.phase, .cannotPlay)
  }

  private func playerOpenedOffThePage(landPage: Bool) async throws -> (rig: TogetherPageRig, old: Video) {
    let rig = try TogetherPageRig(landings: Self.landings, live: true, test: self)
    try rig.serveFiles()
    if landPage { await rig.openLandPage() } else { await rig.openPage() }
    rig.choose(["b"])
    let videos = try XCTUnwrap(rig.services.catalog.state.catalog?.videos)
    try rig.model.handle(.watch(XCTUnwrap(videos.first { $0.id == "now" }), WatchOptions()))
    let old = try XCTUnwrap(videos.first { $0.id == "a" })
    rig.model.handle(.watch(old, WatchOptions()))
    return (rig, old)
  }

  func testLandTogetherFromAPlayerOpenedOffTheLaunchPageOpensTheLandPage() async throws {
    let (rig, old) = try await playerOpenedOffThePage(landPage: false)

    rig.model.handle(.landTogetherWith(old, .booster))

    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.model.together?.mode, .land(.booster))
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
  }

  func testLaunchTogetherFromAPlayerOpenedOffTheLandPageOpensTheLaunchPage() async throws {
    let (rig, old) = try await playerOpenedOffThePage(landPage: true)

    rig.model.handle(.launchTogetherWith(old))

    XCTAssertEqual(rig.model.screen.name, "launchTogether")
    XCTAssertEqual(rig.model.together?.mode, .launch)
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"])
  }

  func testShipsFromAPlayerOpenedOffTheBoosterPageDropsWhatHasNoShipLanding() async throws {
    let (rig, old) = try await playerOpenedOffThePage(landPage: true)

    rig.model.handle(.landTogetherWith(old, .ship))

    XCTAssertEqual(rig.model.together?.mode, .land(.ship))
    XCTAssertEqual(rig.model.together?.choices.ids, ["a"], "a booster-only launch stayed on the ships page")
  }

  func testLandTogetherSaysNothingAboutTimesWhereLaunchTogetherDoes() async throws {
    let rig = try makeRig()
    await rig.openLandPage()
    rig.choose(["a", "b"])
    await rig.sync()
    XCTAssertNil(rig.model.togetherApartLine, "the files give a liftoff without decimals")

    rig.model.handle(.launchTogether)
    rig.choose(["a", "b"])
    await rig.sync()
    XCTAssertEqual(rig.model.togetherApartLine, TogetherWords.apartLine)
  }
}

extension TogetherPageRig {
  func opened(land chosen: [String]) async throws -> MultiviewModel {
    await openLandPage()
    choose(chosen)
    await sync()
    return try await start()
  }
}
