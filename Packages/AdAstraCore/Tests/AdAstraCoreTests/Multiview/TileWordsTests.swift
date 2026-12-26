@testable import AdAstraCore
import XCTest

final class TileWordsTests: XCTestCase {
  private func tile(
    title: String = "Flight 16", isLive: Bool = true, behind: String? = nil, headsUp: String? = nil, phase: TilePhase = .playing,
    hasSound: Bool = true
  ) -> TileDescription {
    TileDescription(
      title: title, isLive: isLive, behind: behind, headsUp: headsUp, phase: phase, hasSound: hasSound,
      position: 2, count: 4
    )
  }

  func testALiveTileWithSoundReadsTitleLiveCountdownSoundAndPlace() {
    XCTAssertEqual(
      TileWords.spoken(tile(headsUp: "Liftoff in 3:32")), "Flight 16, live, Liftoff in 3:32, sound on, 2 of 4"
    )
  }

  func testAShortFormInTheHeadsUpIsSaidInFull() {
    XCTAssertEqual(
      TileWords.spoken(tile(headsUp: "Booster RUD coming up")),
      "Flight 16, live, Booster rapid unscheduled disassembly coming up, sound on, 2 of 4"
    )
    XCTAssertEqual(
      TileWords.spoken(tile(headsUp: "T-14:05")), "Flight 16, live, T minus 14 minutes 5 seconds, sound on, 2 of 4"
    )
    XCTAssertEqual(TileWords.spoken(tile(headsUp: "T-0:21")), "Flight 16, live, T minus 21 seconds, sound on, 2 of 4")
    XCTAssertEqual(
      TileWords.spoken(tile(headsUp: "SECO in about 2 min")),
      "Flight 16, live, second engine cutoff in about 2 min, sound on, 2 of 4"
    )
  }

  func testAShortFormInTheTitleIsSaidInFullAndAPlainSentenceIsNot() {
    XCTAssertEqual(
      TileWords.spoken(tile(title: "RTLS Test", headsUp: "Max Q in about 1 min")),
      "return to launch site Test, live, Max Q in about 1 min, sound on, 2 of 4"
    )
  }

  func testBehindLiveSaysLiveBroadcastAndHowFarBehind() {
    XCTAssertEqual(
      TileWords.spoken(tile(behind: "12 min behind", hasSound: false)),
      "Flight 16, live broadcast, 12 min behind, 2 of 4"
    )
  }

  func testARecordingNamesNoLiveWords() {
    XCTAssertEqual(TileWords.spoken(tile(isLive: false)), "Flight 16, sound on, 2 of 4")
  }

  func testEachTroubleStateIsSpokenInItsOwnWords() {
    XCTAssertEqual(TileWords.spoken(tile(phase: .opening)), "Flight 16, live, sound on, 2 of 4")
    XCTAssertEqual(TileWords.spoken(tile(phase: .reconnecting)), "Flight 16, live, Reconnecting, sound on, 2 of 4")
    XCTAssertEqual(TileWords.spoken(tile(isLive: false, phase: .ended)), "Flight 16, Ended, sound on, 2 of 4")
    XCTAssertEqual(
      TileWords.spoken(tile(isLive: false, phase: .cannotPlay)), "Flight 16, This Video Can't Play, sound on, 2 of 4"
    )
  }

  func testAnnouncementsUseTheDesignedWords() {
    XCTAssertEqual(
      TileWords.opened(liveCount: 2, soundTitle: "Starlink Mission"),
      "2 broadcasts are live. Sound is on Starlink Mission."
    )
    XCTAssertEqual(TileWords.dropped("Flight 16"), "Flight 16 stopped. Reconnecting.")
    XCTAssertEqual(TileWords.back("Flight 16"), "Flight 16 is back.")
    XCTAssertEqual(TileWords.ended("Flight 16", soundMovedTo: nil), "Flight 16 has ended.")
    XCTAssertEqual(
      TileWords.ended("Flight 16", soundMovedTo: "Starlink Mission"),
      "Flight 16 has ended. Sound moved to Starlink Mission."
    )
    XCTAssertEqual(TileWords.cannotPlay("Flight 16"), "Flight 16 can't play.")
  }

  func testTheLineThatCountsTheOnesLeftOut() {
    XCTAssertEqual(TileWords.moreLive(1), "1 more broadcast is live. Press Down to see it.")
    XCTAssertEqual(TileWords.moreLive(3), "3 more broadcasts are live. Press Down to see them.")
  }

  func testTheLineForANewBroadcastNamesItAndSaysWhatToPress() {
    XCTAssertEqual(TileWords.liveLine("Flight 16", canAdd: true), "Flight 16 is live. Press Down to add it.")
  }

  func testAFinishedVideoShowsItsPlaceAndLength() {
    XCTAssertEqual(TileWords.progress(position: 83, duration: 3600), "1:23 of 1:00:00")
    XCTAssertEqual(TileWords.progress(position: 0, duration: 95), "0:00 of 1:35")
    XCTAssertEqual(TileWords.progress(position: 3725.9, duration: 7200), "1:02:05 of 2:00:00")
  }

  func testAVideoWithNoLengthOrAnOddPlaceShowsNothing() {
    XCTAssertNil(TileWords.progress(position: 5, duration: nil))
    XCTAssertNil(TileWords.progress(position: 5, duration: 0))
    XCTAssertNil(TileWords.progress(position: .nan, duration: 60))
    XCTAssertEqual(TileWords.progress(position: -3, duration: 60), "0:00 of 1:00")
    XCTAssertEqual(TileWords.progress(position: 90, duration: 60), "1:00 of 1:00")
  }

  func testAHeadsUpIsShortenedWithoutLosingItsTime() {
    XCTAssertEqual(TileWords.short("Booster Landing in about 2 min"), "Booster Landing in 2 min")
  }
}
