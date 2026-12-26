import AdAstraCore
import AdAstraTestSupport
@testable import AdAstraTV
import XCTest

@MainActor
final class CountdownModelTests: XCTestCase {
  private typealias Feed = ManifestFeed

  private final class Spoken {
    var words: [String] = []
  }

  private struct Bed {
    let fixture: AppFixture
    let countdown: CountdownModel
    let wake: WakeLock
    let spoken: Spoken
  }

  private func open(
    _ launches: [(String, Double)], precision: String = "minute", videos: [[String: Any]] = [], on id: String = "a",
    holdsTimers: Bool = false
  ) async throws -> Bed {
    let fixture = try AppFixture(test: self)
    let entries = launches.map {
      Feed.plannedLaunch($0.0, at: fixture.clock.addingTimeInterval($0.1), precision: precision)
    }
    for (name, seconds) in launches {
      fixture.serveFile(
        name, "scheduled", planned: precision == "day" ? nil : fixture.clock.addingTimeInterval(seconds)
      )
    }
    let ok = await fixture.openWith(videos, launches: entries)
    XCTAssertTrue(ok)
    fixture.model.handle(.countdown(launchID: id))
    fixture.model.viewerActed = false
    let spoken = Spoken()
    let wake = WakeLock()
    let countdown = CountdownModel(
      launchID: id, model: fixture.model, holdsTimers: { holdsTimers }, announce: { spoken.words.append($0) },
      wakeLock: wake
    )
    countdown.start()
    addTeardownBlock { @MainActor in countdown.stop() }
    await fixture.pass(2)
    return Bed(fixture: fixture, countdown: countdown, wake: wake, spoken: spoken)
  }

  private func playing(_ fixture: AppFixture) -> PlayerModel? {
    if case let .player(model, _) = fixture.model.screen { model } else { nil }
  }

  func testTheTVStaysAwakeWhileTheStartIsPromisedAndNotAnHourAfterIt() async throws {
    let bed = try await open([("a", 3 * 86400)])
    XCTAssertTrue(bed.wake.reasons.contains(CountdownModel.wakeReason))
    XCTAssertEqual(bed.countdown.promises, ["No broadcast announced yet.", "The broadcast starts here automatically."])
    bed.countdown.stop()
    XCTAssertTrue(bed.wake.reasons.isEmpty, "the screen left the TV awake")

    let near = try await open([("a", 600)])
    XCTAssertTrue(near.wake.reasons.contains(CountdownModel.wakeReason))
    await near.fixture.pass(598 + 3599)
    XCTAssertTrue(near.wake.reasons.contains(CountdownModel.wakeReason), "the TV slept before an hour had passed")
    await near.fixture.pass(3)
    XCTAssertTrue(near.wake.reasons.isEmpty, "the TV stayed awake past an hour")
  }

  func testADateOnlyLaunchKeepsNeitherTheTVAwakeNorThePromise() async throws {
    let bed = try await open([("a", 2 * 86400)], precision: "day")

    XCTAssertTrue(bed.wake.reasons.isEmpty)
    XCTAssertEqual(bed.countdown.promises, [])
    XCTAssertEqual(bed.countdown.words.detail, "No time yet.")
  }

  func testABroadcastInTheListLeavesOnlyThePromiseOfAnAutomaticStart() async throws {
    let bed = try await open([("a", 3 * 86400)], videos: [Feed.broadcast("show", of: "a", state: "upcoming")])

    XCTAssertEqual(bed.countdown.promises, ["The broadcast starts here automatically."])
    XCTAssertEqual(bed.countdown.plainLine, "About show.")
  }

  func testWithNoPictureOfItsOwnItShowsTheNewestPastLaunchOfTheSameRocketAndSaysWhichItIs() async throws {
    let zone = NSTimeZone.default
    NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
    defer { NSTimeZone.default = zone }
    func launch(_ id: String, _ rocket: String) -> [String: Any] { ["id": id, "title": "Launch \(id)", "rocket": rocket] }
    func video(_ id: String, daysAgo: Double, state: String = "ended", hasPicture: Bool = true) -> [String: Any] {
      var video = Feed.video(id, state: state, minutesAgo: daysAgo * 1440, launchID: id)
      if hasPicture { video["images"] = ["wide": "\(Feed.root)/\(id).jpg"] }
      return video
    }
    let past = [
      launch("older", "falcon-9"), launch("newer", "falcon-9"), launch("bare", "falcon-9"), launch("other", "starship"),
      launch("soon", "falcon-9"),
    ]
    let videos = [
      video("a", daysAgo: -1, state: "upcoming", hasPicture: false), video("soon", daysAgo: -2, state: "upcoming"),
      video("other", daysAgo: 1),
      video("bare", daysAgo: 2, hasPicture: false), video("newer", daysAgo: 6), video("older", daysAgo: 9),
    ]
    let bed = try await open([("a", 86000)], videos: videos)
    var planned = Feed.plannedLaunch("a", at: bed.fixture.clock.addingTimeInterval(86000))
    XCTAssertNil(bed.countdown.picture, "a picture with no rocket known")

    planned["rocket"] = "falcon-9"
    bed.fixture.publish(videos, launches: [planned] + past)
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.picture?.id, "newer")
    XCTAssertEqual(bed.countdown.picture.flatMap(bed.countdown.pictureLine), "Pictured: Title newer, December 18")

    let own = video("a", daysAgo: -1, state: "upcoming")
    bed.fixture.publish([own] + videos.dropFirst(), launches: [planned] + past)
    await bed.fixture.refreshCatalog()
    XCTAssertEqual(bed.countdown.picture?.id, "a")
    XCTAssertNil(bed.countdown.picture.flatMap(bed.countdown.pictureLine))
  }

  func testItRestsAfterTwentySecondsAndTheFirstPressOnlyWakesIt() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(17)
    XCTAssertFalse(bed.countdown.isResting)
    await bed.fixture.pass(1)
    XCTAssertTrue(bed.countdown.isResting, "no rest after 20 seconds")

    bed.countdown.wakeFromRest()

    XCTAssertFalse(bed.countdown.isResting)
    XCTAssertEqual(bed.fixture.model.screen.name, "countdown", "the waking press did something else")
    await bed.fixture.pass(19)
    XCTAssertFalse(bed.countdown.isResting, "the timer was not started again")
    await bed.fixture.pass(1)
    XCTAssertTrue(bed.countdown.isResting)
  }

  func testAPressWhileAwakeStartsTheTwentySecondsAgain() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(15)
    bed.countdown.pressedWhileAwake()
    await bed.fixture.pass(10)
    XCTAssertFalse(bed.countdown.isResting)
    await bed.fixture.pass(10)
    XCTAssertTrue(bed.countdown.isResting)
  }

  func testAPressDuringRestDoesNotStartTheTimer() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(18)
    XCTAssertTrue(bed.countdown.isResting)

    bed.countdown.pressedWhileAwake()

    XCTAssertTrue(bed.countdown.isResting, "an observed press woke it before the screen did")
  }

  func testTheRestingClockMovesEveryThirtySecondsAndComesRoundAfterFourSpots() async throws {
    let bed = try await open([("a", 3 * 86400)])
    await bed.fixture.pass(18)
    var spots = [bed.countdown.spot]

    for _ in 0 ..< 4 {
      await bed.fixture.pass(29)
      XCTAssertEqual(bed.countdown.spot, spots.last, "the clock moved early")
      await bed.fixture.pass(1)
      spots.append(bed.countdown.spot)
    }

    XCTAssertEqual(spots, [0, 1, 2, 3, 0])
  }

  func testItNeverRestsWhileAssistiveTimersAreHeld() async throws {
    let bed = try await open([("a", 3 * 86400)], holdsTimers: true)

    await bed.fixture.pass(120)

    XCTAssertFalse(bed.countdown.isResting)
  }

  func testItsOwnBroadcastGoingLiveStartsWithNoOfferAndASoundRise() async throws {
    let bed = try await open([("a", 600)])
    let fixture = bed.fixture
    fixture.publish([Feed.broadcast("show", of: "a")], launches: [Feed.plannedLaunch("a", at: fixture.clock.addingTimeInterval(590))])

    await fixture.refreshCatalog()

    let player = try XCTUnwrap(playing(fixture), "the broadcast did not start: \(fixture.model.screen.name)")
    XCTAssertEqual(player.video.id, "show")
    XCTAssertFalse(player.options.showsOffer)
    XCTAssertEqual(player.options.soundRise, 5)
    XCTAssertTrue(bed.wake.reasons.isEmpty, "the screen left the TV awake")
  }

  func testABroadcastThatIsAlreadyLiveOnOpeningStartsAtOnce() async throws {
    let bed = try await open([("a", 600)], videos: [Feed.broadcast("show", of: "a")])

    XCTAssertEqual(playing(bed.fixture)?.video.id, "show")
  }

  func testAnotherBroadcastGoingLiveShowsTheNoticeAndTheCountdownGoesOnAndStartsItsOwn() async throws {
    let bed = try await open([("a", 600)])
    let fixture = bed.fixture
    let launch = Feed.plannedLaunch("a", at: fixture.clock.addingTimeInterval(590))
    fixture.publish([Feed.broadcast("other", of: "z")], launches: [launch])

    await fixture.refreshCatalog()

    XCTAssertEqual(fixture.model.screen.name, "countdown", "an unrelated broadcast closed the countdown")
    XCTAssertEqual(bed.countdown.liveElsewhere.map(\.id), ["other"])
    XCTAssertTrue(bed.countdown.notice.isShowing)
    XCTAssertEqual(bed.spoken.words, ["Title other is live."])

    fixture.publish([Feed.broadcast("other", of: "z"), Feed.broadcast("show", of: "a")], launches: [launch])
    await fixture.refreshCatalog()

    XCTAssertEqual(playing(fixture)?.video.id, "show")
  }

  func testALaunchThatIsNotTheChosenOneGoesToTheGalleryWithFocusOnTheButton() async throws {
    let bed = try await open([("a", 600), ("b", 7200)], on: "b")

    guard case let .gallery(focus) = bed.fixture.model.screen else { return XCTFail(bed.fixture.model.screen.name) }
    XCTAssertEqual(focus, .nextLaunch)
    XCTAssertFalse(bed.fixture.model.viewerActed, "the automatic exit counted as a press")
    XCTAssertFalse(bed.fixture.model.actedWhileReturning)
  }

  func testNothingIsJudgedBeforeTheFirstListArrives() async throws {
    let fixture = try AppFixture(test: self)
    fixture.fetcher.reply(.hang)
    fixture.model.start()
    fixture.model.show(.countdown(launchID: "a"))
    let countdown = CountdownModel(launchID: "a", model: fixture.model, holdsTimers: { false }, announce: { _ in }, wakeLock: WakeLock())
    countdown.start()
    addTeardownBlock { @MainActor in countdown.stop() }

    await fixture.pass(5)
    XCTAssertEqual(fixture.model.screen.name, "countdown", "it left before it could know")

    fixture.answer(Feed.data([], launches: [Feed.plannedLaunch("other", at: fixture.clock.addingTimeInterval(600))]))
    let left = await waitUntil { fixture.model.screen.name == "gallery" }
    XCTAssertTrue(left, "a launch that is not chosen stayed open")
  }

  func testAHoldAndTheClockRunningAgainAreAnnouncedOnce() async throws {
    let bed = try await open([("a", 600)])
    XCTAssertEqual(bed.countdown.state, .ticking(remaining: 598, planned: bed.fixture.clock.addingTimeInterval(598)))
    let planned = bed.fixture.clock.addingTimeInterval(598)

    bed.fixture.serveFile("a", "holding", planned: planned)
    await bed.fixture.pass(6)
    XCTAssertEqual(bed.countdown.state, .hold)
    await bed.fixture.pass(5)

    bed.fixture.serveFile("a", "scheduled", planned: planned.addingTimeInterval(600))
    await bed.fixture.pass(6)
    XCTAssertEqual(bed.spoken.words, ["Launch a: countdown on hold.", "Launch a: countdown running again."])
  }

  func testAScrubShowsAndAnnouncesCalledOffInThePlainWordsAndScrubbedWithTheTermsOn() async throws {
    for terms in [false, true] {
      let bed = try await open([("a", 600)])
      bed.fixture.model.services.preferences.spaceflightTerms = terms
      bed.fixture.serveFile("a", "scrubbed")
      await bed.fixture.pass(6)
      XCTAssertEqual(bed.countdown.state, .calledOff)
      let said = terms ? "Launch scrubbed" : "Launch called off"
      XCTAssertEqual(bed.countdown.words.main, said)
      XCTAssertEqual(bed.countdown.words.spoken, said)
      XCTAssertEqual(bed.spoken.words, ["Launch a: \(said.lowercased())."])
    }
  }

  func testAnotherLaunchBecomingTheChosenOneIsNotAnnouncedUnderThisName() async throws {
    let bed = try await open([("a", 600), ("b", 7200)])
    let fixture = bed.fixture
    fixture.serveFile("a", "holding", planned: fixture.clock.addingTimeInterval(598))
    await fixture.pass(6)
    XCTAssertEqual(bed.spoken.words, ["Launch a: countdown on hold."])

    fixture.publish(launches: [Feed.plannedLaunch("b", at: fixture.clock.addingTimeInterval(7200))])
    await fixture.refreshCatalog()
    await fixture.pass(2)

    XCTAssertEqual(fixture.model.screen.name, "gallery")
    XCTAssertEqual(bed.spoken.words, ["Launch a: countdown on hold."], "another launch's state was read out")
  }
}
