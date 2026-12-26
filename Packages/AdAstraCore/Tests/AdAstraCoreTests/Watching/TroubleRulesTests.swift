@testable import AdAstraCore
import XCTest

final class TroubleRulesTests: XCTestCase {
  private let now = ManifestBuilder.date("2026-12-23T20:00:00Z")
  private let stream = URL(string: "https://example.com/a.m3u8")!
  private let allOn = VideoFilters()

  private func video(_ id: String, _ kind: VideoKind = .broadcast, state: BroadcastState? = .ended) -> Video {
    Video(
      id: id, kind: kind, title: id, description: "", date: ManifestBuilder.date("2026-12-01T10:00:00Z"),
      state: kind == .postedVideo ? nil : state, streamURL: stream
    )
  }

  private func catalog(_ videos: [Video]) -> Catalog {
    Catalog(
      generatedAt: ManifestBuilder.date("2026-12-23T19:59:00Z"), refreshSeconds: 60, videos: videos, launches: []
    )
  }

  private func notice(_ state: CatalogState, _ filters: VideoFilters? = nil) -> TroubleNotice? {
    TroubleRules.notice(for: state, filters: filters ?? allOn, now: now)
  }

  func testOfflineWithASavedCopyDimsTheStillsAndOffersTryAgain() {
    let shown = notice(.noConnection(catalog([video("a")])))

    XCTAssertEqual(shown?.title, "No Connection")
    XCTAssertEqual(shown?.message, "Videos will be ready to play when this Apple TV is back online.")
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertEqual(shown?.afterFailedTry, "Checked again. Still offline.")
    XCTAssertTrue(TroubleRules.dimsStills(in: .noConnection(catalog([video("a")]))))
  }

  func testOfflineWithNothingSavedSaysVideosWillAppear() {
    let shown = notice(.noConnection(nil))

    XCTAssertEqual(shown?.title, "No Connection")
    XCTAssertEqual(shown?.message, "Videos will appear when this Apple TV is back online.")
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertEqual(shown?.afterFailedTry, "Checked again. Still offline.")
    XCTAssertFalse(TroubleRules.dimsStills(in: .noConnection(nil)))
  }

  func testServerTroubleWithNothingSavedSaysVideosArentAvailable() {
    let shown = notice(.unavailable)

    XCTAssertEqual(shown?.title, "Videos aren't available right now.")
    XCTAssertNil(shown?.message)
    XCTAssertEqual(shown?.button, .tryAgain)
    XCTAssertEqual(shown?.afterFailedTry, "Checked again. Still unavailable.")
  }

  func testServerTroubleWithASavedCopyLooksAsUsual() {
    let state = CatalogState.ready(catalog([video("a")]), .saved)

    XCTAssertNil(notice(state))
    XCTAssertFalse(TroubleRules.dimsStills(in: state))
  }

  func testAFreshListWithVideosAndTheWaitingStateHaveNoNotice() {
    XCTAssertNil(notice(.ready(catalog([video("a")]), .fresh)))
    XCTAssertNil(notice(.waiting))
    XCTAssertFalse(TroubleRules.dimsStills(in: .waiting))
  }

  func testNothingLeftWithBroadcastsOffSaysSoInOneSentenceAndOffersShowAll() {
    let state = CatalogState.ready(catalog([video("cast"), video("clip", .postedVideo)]), .fresh)
    let postedOnly = VideoFilters(showsBroadcasts: false, showsVideos: true)

    XCTAssertEqual(notice(ready([video("cast")]), postedOnly)?.title, "Nothing to Show")
    XCTAssertEqual(notice(ready([video("cast")]), postedOnly)?.message, "Broadcasts are off in All Videos.")
    XCTAssertEqual(notice(ready([video("cast")]), postedOnly)?.button, .showAll)
    XCTAssertNil(notice(state, postedOnly), "a posted video is left to show")
  }

  func testNothingLeftWithPostedVideosOffSaysSoInOneSentenceAndOffersShowAll() {
    XCTAssertEqual(
      notice(ready([video("clip", .postedVideo)]), .firstChoice),
      TroubleNotice(title: "Nothing to Show", message: "Posted videos are off in All Videos.", button: .showAll)
    )
  }

  func testAnEmptyLibrarySaysSoAndOffersTryAgainWhateverTheChoice() {
    for filters in [allOn, .firstChoice] {
      let empty = notice(ready([]), filters)
      XCTAssertEqual(empty?.title, "No Videos Yet")
      XCTAssertEqual(empty?.button, .tryAgain)
      XCTAssertNotNil(empty?.afterFailedTry)
    }
  }

  func testALiveVideoShowsWhateverTheFiltersSay() {
    let state = ready([video("now", state: .live)])

    XCTAssertNil(notice(state, VideoFilters(showsBroadcasts: false, showsVideos: false)))
  }

  func testTheVideosTabLineSaysWhatTheChoiceHidesAndNothingYetOnlyWhenThereIsNothing() {
    let postedOnly = catalog([video("clip", .postedVideo)])
    let broadcastOnly = catalog([video("cast")])
    func line(_ catalog: Catalog?, _ filters: VideoFilters) -> String {
      TroubleRules.tabLine(catalog: catalog, filters: filters, now: now)
    }

    XCTAssertEqual(line(postedOnly, .firstChoice), "Posted videos are off in All Videos.")
    XCTAssertEqual(line(broadcastOnly, VideoFilters(showsBroadcasts: false)), "Broadcasts are off in All Videos.")
    XCTAssertEqual(line(catalog([]), .firstChoice), "Nothing to show yet.")
    XCTAssertEqual(line(catalog([]), VideoFilters(showsBroadcasts: false)), "Nothing to show yet.")
    XCTAssertEqual(line(nil, .firstChoice), "Nothing to show yet.")
    XCTAssertEqual(line(postedOnly, allOn), "Nothing to show yet.", "nothing is hidden, so the words would be wrong")
  }

  func testTheHiddenWordsNeedAHiddenKindAndAnEmptyShownList() {
    let cast = video("cast")
    let clip = video("clip", .postedVideo)

    XCTAssertEqual(
      TroubleRules.hiddenWords(shown: [], all: [clip], filters: .firstChoice), "Posted videos are off in All Videos."
    )
    XCTAssertEqual(
      TroubleRules.hiddenWords(shown: [], all: [cast], filters: VideoFilters(showsBroadcasts: false)),
      "Broadcasts are off in All Videos."
    )
    XCTAssertNil(TroubleRules.hiddenWords(shown: [], all: [], filters: .firstChoice))
    XCTAssertNil(TroubleRules.hiddenWords(shown: [cast], all: [cast, clip], filters: .firstChoice))
  }

  func testOfflineOutranksAnEmptyList() {
    XCTAssertEqual(notice(.noConnection(catalog([])))?.title, "No Connection")
  }

  private func ready(_ videos: [Video]) -> CatalogState {
    .ready(catalog(videos), .fresh)
  }
}
