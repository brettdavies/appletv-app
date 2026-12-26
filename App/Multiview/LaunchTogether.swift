import AdAstraCore
import Foundation
import Observation

/// Keeps past launches in step: one start for all, one clock, and a correction only when something moved them.
@MainActor @Observable
final class LaunchTogether {
  static let holdSeconds: Double = 10
  static let joinLeadSeconds: Double = 2

  struct Run {
    let serial: Int
    let target: Double
    var pending: Set<String>
    var placed: [String: Double] = [:]
    var failed: Set<String> = []
  }

  private(set) var isOn = false
  var mode = TogetherMode.launch
  let readout = SharedClock()

  @ObservationIgnored unowned let multiview: MultiviewModel
  @ObservationIgnored var keeper = StepKeeper()
  @ObservationIgnored var viewerWantsPlay = true
  @ObservationIgnored var pendingCheck = false
  @ObservationIgnored var serial = 0
  @ObservationIgnored var run: Run?
  @ObservationIgnored var holding: String?
  @ObservationIgnored var joining: Set<String> = []
  @ObservationIgnored var jobs: [Task<Void, Never>] = []
  @ObservationIgnored var joinJobs: [String: [Task<Void, Never>]] = [:]
  @ObservationIgnored var knownClock: Double?
  @ObservationIgnored var droppedJoins: Set<String> = []
  @ObservationIgnored var rowFiles = LaunchFileRequests()
  @ObservationIgnored var zeros: [String: Zero] = [:]

  init(multiview: MultiviewModel) {
    self.multiview = multiview
  }

  var services: AppServices { multiview.services }
  var usesTerms: Bool { services.preferences.spaceflightTerms }
  var tiles: [TileModel] { multiview.tiles }
  var active: [TileModel] {
    tiles.filter { !$0.playback.isOver && !$0.isLent && $0.phase != .reconnecting && zero(of: $0) != nil }
  }

  var members: [TileModel] { active.filter { !joining.contains($0.id) } }
  var steady: [TileModel] { members.filter { !$0.isHeldByTogether } }

  var controls: TogetherControls {
    if isOn { return .on(hasNextMoment: nextMomentSeconds != nil, mode: mode) }
    return canLaunch ? .offered : .unavailable
  }

  var canLaunch: Bool { TogetherRules.isOffered(for: tiles.map(\.video), mode: .launch, file: file(of:)) }

  /// The target while a start is prepared, as the pictures sit at their own zeros then; otherwise the sound picture's.
  var sharedClock: Double? { run?.target ?? leader(among: members).flatMap(clock(of:)) }

  private var nextMomentSeconds: Double? {
    guard let now = sharedClock else { return nil }
    return TogetherRules.nextMoment(after: now, in: momentPictures, mode: mode)
  }

  var momentPictures: [(zero: Date, moments: [Moment])] {
    active.compactMap { tile in zero(of: tile).map { (zero: $0, moments: moments(of: tile)) } }
  }

  func file(of video: Video) -> LaunchFile? {
    video.launchID.flatMap { services.launches.launchFile($0) }
  }

  func zero(of tile: TileModel) -> Date? {
    TogetherRules.zero(of: tile.video, file: file(of: tile.video), mode: mode)
  }

  func moments(of tile: TileModel) -> [Moment] {
    Moments.list(from: file(of: tile.video), liveEdge: nil, words: services.launchWords(for: tile.video.launchID))
  }

  func leader(among group: [TileModel]) -> TileModel? {
    group.first { $0.id == multiview.soundID } ?? group.first
  }

  func readings(of group: [TileModel]) -> [StepReading] {
    group.map { tile in
      let position = tile.player.position
      return StepReading(id: tile.id, position: position, clock: clock(of: tile, at: position))
    }
  }

  func tile(_ id: String) -> TileModel? { multiview.tile(id) }

  /// Turns on for the pictures that can line up; each one in `left` says it can't play.
  func turnOn(_ wanted: TogetherMode, leavingOut left: Set<String> = []) {
    let staying = tiles.filter { !left.contains($0.id) }
    guard !isOn, TogetherRules.isOffered(for: staying.map(\.video), mode: wanted, file: file(of:)) else { return }
    mode = wanted
    multiview.holdsStart = false
    for tile in tiles where left.contains(tile.id) { tile.apply(tile.playback.addressClosed()) }
    isOn = true
    for tile in tiles { tile.setTogether(true) }
    begin(clock: nil, plays: viewerWantsPlay)
  }

  func turnOff() {
    guard isOn else { return }
    cancelWork()
    isOn = false
    mode = .launch
    for tile in tiles {
      tile.setTogether(false)
      tile.spot.wantsToPlay = viewerWantsPlay
    }
    if viewerWantsPlay {
      for tile in tiles where !tile.playback.isOver && !tile.isLent && !tile.player.wantsToPlay { tile.player.play() }
    }
    keeper = StepKeeper()
    viewerWantsPlay = true
    pendingCheck = false
    knownClock = nil
    zeros = [:]
    droppedJoins = []
    readout.hide()
    releaseRowFiles()
  }

  func close() {
    cancelWork()
    releaseRowFiles()
  }

  func startAgain() {
    guard isOn else { return }
    begin(clock: nil)
  }

  func nextMoment() {
    guard isOn, let now = sharedClock, let moment = TogetherRules.nextMoment(after: now, in: momentPictures, mode: mode)
    else { return }
    begin(clock: TogetherRules.target(forMoment: moment))
  }

  /// A press while the pictures are being lined up is kept, and decides whether they play once they are.
  func togglePlayPause() {
    guard !multiview.holdsStart, run == nil, holding == nil else { return viewerWantsPlay.toggle() }
    if viewerWantsPlay {
      viewerWantsPlay = false
      for tile in active { tile.player.pause() }
    } else {
      viewerWantsPlay = true
      resumeAfterPause(steady)
    }
  }

  func tick() {
    guard isOn else { return }
    refreshReadout()
    guard pendingCheck, viewerWantsPlay, run == nil, holding == nil, joining.isEmpty, !multiview.isFullScreen,
          !multiview.isInBackground
    else { return }
    check()
  }

  private func check() {
    let group = steady
    guard let lead = leader(among: group) else { return }
    let host = lead.player.hostTime
    let readings = readings(of: group)
    let verdict = keeper.check(readings, leader: lead.id, isPlaying: true, hostTime: host)
    if verdict != .settling { logCheck(group, readings: readings, leader: lead.id) }
    switch verdict {
    case .settling:
      break
    case .inStep:
      pendingCheck = false
    case let .correct(plan):
      send(plan)
    case let .startAgain(clock):
      pendingCheck = false
      begin(clock: clock)
    }
  }

  func send(_ plan: StepPlan) {
    for start in plan.starts { tile(start.id)?.player.start(at: start.at, hostTime: plan.hostTime) }
  }

  func resumeAfterPause(_ members: [TileModel]) {
    guard let lead = leader(among: members) else { return }
    let group = readings(of: members)
    let miss = StepKeeper.largestMiss(group, leader: lead.id)
    if miss > StepKeeper.startAgainSeconds, let clock = clock(of: lead) { return begin(clock: clock) }
    let host = lead.player.hostTime
    let aligns = miss > StepKeeper.toleranceSeconds
    send(StepKeeper.plan(group, leader: lead.id, isPlaying: false, hostTime: host, aligns: aligns))
    keeper.started(at: host)
    viewerWantsPlay = true
    pendingCheck = true
  }
}
