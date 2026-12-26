import AdAstraCore
import Foundation
import Observation

/// What the list shows and Start plays: the chosen launches, else the ready-made pair.
struct TogetherPlan {
  let mode: TogetherMode
  let chosen: [Video]
  let pair: [Video]
  let start: [Video]

  var canStart: Bool { start.count >= TogetherChoices.minimum }
  var listed: [Video] { chosen.isEmpty ? pair : chosen }
}

@MainActor @Observable
final class TogetherModel {
  enum ListTarget: Equatable {
    case row(String), start, still
  }

  var choice = LaunchChoice()
  private(set) var mode: TogetherMode
  private(set) var choices = TogetherChoices()
  /// What the last change of kind took out of the list, until the list changes again.
  private(set) var removedLine: String?
  @ObservationIgnored var hasStarted = false
  let playerReturn: MultiviewModel.PlayerReturn?
  @ObservationIgnored private var files = LaunchFileRequests()

  init(
    mode: TogetherMode = .launch, choosing ids: [String] = [], returningTo playerReturn: MultiviewModel.PlayerReturn? = nil
  ) {
    self.mode = mode
    choices = TogetherChoices(ids)
    self.playerReturn = playerReturn
  }

  /// Where focus goes after a launch leaves the list: the next one, else Start, else the launch left, else a still.
  static func target(afterRemovingAt index: Int, remaining: [String], hasPair: Bool) -> ListTarget {
    if remaining.indices.contains(index) { return .row(remaining[index]) }
    if remaining.count >= TogetherChoices.minimum || (remaining.isEmpty && hasPair) { return .start }
    return remaining.last.map(ListTarget.row) ?? .still
  }

  func plan(on page: LaunchPage, in catalog: Catalog?, isDimmed: Bool) -> TogetherPlan {
    let mode = page.kind.map(TogetherMode.land) ?? .launch
    guard let catalog else { return TogetherPlan(mode: mode, chosen: [], pair: [], start: []) }
    let byID = Dictionary(catalog.videos.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let chosen = choices.ids.compactMap { byID[$0] }
    let pair = TogetherLibrary.readyPair(on: page, in: catalog).map { [$0.first, $0.second] } ?? []
    let start = isDimmed ? [] : TogetherLibrary.start(choices: choices, on: page, in: catalog)
    return TogetherPlan(mode: mode, chosen: chosen, pair: pair, start: start)
  }

  /// Lines Land Together up on `kind`, and keeps the chosen launches that have it. Says how many it took out.
  func change(to kind: LandingKind, in catalog: Catalog?) -> Int {
    mode = .land(kind)
    let removed = catalog.map { choices.drop(notOffering: kind, in: $0) } ?? 0
    removedLine = TogetherWords.removedAnnouncement(count: removed, kind: kind)
    return removed
  }

  @discardableResult
  func press(_ id: String) -> TogetherChoices.Answer {
    removedLine = nil
    return choices.press(id)
  }

  /// Asks for the launch files of what Start plays, and for no others.
  func sync(_ plan: TogetherPlan, in catalog: Catalog?, store: LaunchStore) {
    guard let catalog else { return }
    choices.drop(missingFrom: catalog, mode: plan.mode)
    var wanted: [String: URL] = [:]
    for video in plan.start {
      if let id = video.launchID, let url = catalog.launchFileURL(of: video) { wanted[id] = url }
    }
    files.sync(to: wanted, store: store)
  }

  func release(store: LaunchStore) {
    files.releaseAll(store: store)
  }
}

extension AppServices {
  func togetherPage(_ choice: LaunchChoice, mode: TogetherMode = .launch, at now: Date, calendar: Calendar) -> LaunchPage {
    let shown = catalog.state.catalog ?? Catalog(generatedAt: now, refreshSeconds: 60, videos: [], launches: [])
    return LaunchNarrowing.togetherPage(in: shown, choice: choice, mode: mode, now: now, calendar: calendar)
  }

  var offersLanding: Bool {
    catalog.state.catalog.map { TogetherLibrary.offersLanding(in: $0) } ?? false
  }

  var offersTogether: Bool {
    catalog.state.catalog.map { TogetherLibrary.videos(in: $0).count >= TogetherChoices.minimum } ?? false
  }
}
