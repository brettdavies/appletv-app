import AdAstraCore
import Foundation
import Observation

@MainActor @Observable
final class MultiviewModel {
  static let idleSeconds: Double = 8

  var session: MultiviewSession
  var tiles: [TileModel] = []
  var fullScreenID: String?
  private(set) var isIdle = false
  var controls = ControlsState()
  var backHintTarget: MultiviewFocus?
  var isLiningUp = false
  var liveLine: LiveLine?
  var focusRequest: FocusRequest?
  /// The video waiting for the viewer to choose the picture it replaces.
  var incoming: Video?

  let services: AppServices

  @ObservationIgnored let playbackSession = PlaybackSession()
  @ObservationIgnored var openedFrom = Origin.gallery
  @ObservationIgnored var openedWith: String?
  @ObservationIgnored var cameFromPlayer = false
  @ObservationIgnored var isUnderPlayer = false
  @ObservationIgnored var holdsStart = false
  @ObservationIgnored var isInBackground = false
  @ObservationIgnored var isClosed = false
  @ObservationIgnored var tasks: [Task<Void, Never>] = []
  var focus: MultiviewFocus?
  @ObservationIgnored var isArmed = false
  @ObservationIgnored var controlsLead: String?
  @ObservationIgnored var selectHold: (since: Date, seconds: Double)?
  @ObservationIgnored var lineTimer: Task<Void, Never>?
  @ObservationIgnored var focusSerial = 0
  @ObservationIgnored var announce: @MainActor (String) -> Void = { Announcer.post($0) }
  @ObservationIgnored private var idle: Task<Void, Never>?
  @ObservationIgnored private var closing: Task<Void, Never>?
  @ObservationIgnored lazy var together = LaunchTogether(multiview: self)
  @ObservationIgnored let holdsTimers: @MainActor () -> Bool
  @ObservationIgnored let onAllEnded: @MainActor () -> Void
  @ObservationIgnored var onWatch: @MainActor (Video) -> Void = { _ in }
  @ObservationIgnored private var lastOver: TileModel?
  @ObservationIgnored private var hasShownPicture = false
  @ObservationIgnored let openedIDs: [String]

  init(
    services: AppServices, session: MultiviewSession,
    holdsTimers: @escaping @MainActor () -> Bool = { AssistiveState.shared.holdsTimers },
    onAllEnded: @escaping @MainActor () -> Void
  ) {
    self.services = services
    self.session = session
    openedIDs = session.videos.map(\.id)
    self.holdsTimers = holdsTimers
    self.onAllEnded = onAllEnded
  }

  var soundID: String? { session.soundID }
  var isFullScreen: Bool { fullScreenID != nil || isUnderPlayer }
  var moreLine: String? {
    let more = session.hiddenLive.count
    return more > 0 && !together.isOn ? TileWords.moreLive(more, press: pressToControls) : nil
  }

  var liveWords: String? {
    liveLine.map { TileWords.liveLine($0.title, canAdd: $0.canAdd, press: pressToControls) }
  }

  private var pressToControls: PressDirection { showsControlsHint ? .down : .up }

  /// What the viewer is told when nothing is left to play. A recording that has run out needs no words.
  var endingAlert: AppAlert? {
    guard let tile = lastOver else { return nil }
    if tile.phase == .ended { return tile.video.isLive ? .hasEnded(tile.video) : nil }
    return tile.video.isLive ? .couldNotReconnect(tile.video) : .cannotPlay(tile.video)
  }

  var holdsTitles: Bool { !isIdle || holdsTimers() }

  func tile(_ id: String) -> TileModel? { tiles.first { $0.id == id } }

  func makeTile(_ video: Video) -> TileModel {
    let tile = TileModel(video: video, player: services.makePlayer(), services: services) { [weak self] tile, report in
      self?.received(report, from: tile)
    }
    if together.isOn { tile.setTogether(true) }
    return tile
  }

  func start() {
    guard tiles.isEmpty, !isClosed else { return }
    tiles = session.videos.map(makeTile)
    applyToAll()
    for tile in tiles { tile.start(plays: !holdsStart) }
    if holdsStart { for tile in tiles { tile.holdStill() } }
    openAudioSession()
    announceOpening()
    watchCatalog()
    runTicks()
    openAtStart()
    noteActivity()
    DebugLog.write("multiview opened with \(tiles.count) tiles")
  }

  func close() {
    guard !isClosed else { return }
    isClosed = true
    for task in tasks { task.cancel() }
    tasks = []
    idle?.cancel()
    closing?.cancel()
    lineTimer?.cancel()
    together.close()
    for tile in tiles { tile.close() }
    playbackSession.stop()
    DebugLog.write("multiview closed")
  }

  func togglePlayPause() {
    noteActivity()
    if holdsStart || together.isOn { return together.togglePlayPause() }
    soundID.flatMap(tile)?.togglePlayPause()
  }

  func viewerActed() {
    noteActivity()
  }

  func noteActivity() {
    isIdle = false
    idle?.cancel()
    closing?.cancel()
    guard !holdsTimers() else { return }
    if controls.isOpen {
      if tiles.count > 1 { closing = timer(ControlRules.closeSeconds) { $0.closeControlsByTimer() } }
    } else if hasShownPicture {
      idle = timer(Self.idleSeconds) { $0.isIdle = true }
    }
  }

  func timer(_ seconds: Double, then act: @escaping @MainActor (MultiviewModel) -> Void) -> Task<Void, Never> {
    Task { [weak self] in
      guard let time = self?.services.time else { return }
      do { try await time.sleep(for: seconds) } catch { return }
      guard let self, !holdsTimers() else { return }
      act(self)
    }
  }

  func spoken(_ tile: TileModel) -> String {
    TileWords.spoken(
      TileDescription(
        title: tile.video.title, isLive: tile.video.isLive, behind: tile.behind, headsUp: tile.headsUp,
        phase: tile.phase, hasSound: tile.id == soundID, position: (session.index(of: tile.id) ?? 0) + 1,
        count: tiles.count
      )
    )
  }

  func applyToAll() {
    for tile in tiles where !tile.isLent {
      tile.configure(
        hasSound: tile.id == soundID, maximumHeight: session.maximumHeight, buffer: QualityRules.forwardBuffer
      )
    }
  }

  func received(_ report: TileReport, from tile: TileModel) {
    switch report {
    case .shown:
      guard !hasShownPicture else { return }
      hasShownPicture = true
      noteActivity()
    case .stalled:
      if session.recordStall(at: services.time.now) { applyToAll() }
      together.stalled(tile)
      DebugLog.write("multiview stall on \(tile.id), height limit \(session.maximumHeight)")
    case .replaced:
      if !tile.isLent { applyToAll() }
      together.joined(tile)
    case let .outcome(outcome):
      outcomeReported(outcome, tile)
    }
  }

  private func outcomeReported(_ outcome: TileOutcome, _ tile: TileModel) {
    let title = tile.video.title
    switch outcome {
    case .none, .attempt(isFirst: false):
      break
    case .attempt(isFirst: true):
      say(TileWords.dropped(title))
    case .recovered:
      if !tile.playback.isRelapsing { say(TileWords.back(title)) }
    case .ended, .cannotPlay:
      lastOver = tile
      let moved = session.finish(tile.id)
      applyToAll()
      let other = moved.flatMap(self.tile)?.video.title
      say(outcome == .ended ? TileWords.ended(title, soundMovedTo: other) : TileWords.cannotPlay(title))
      if session.allFinished, !isUnderPlayer { onAllEnded() }
      if case .tile = focus, let sound = soundID, focus != .tile(sound) { requestFocus(.tile(sound)) }
    }
    refreshControls()
  }

  private func say(_ words: String) {
    if !isUnderPlayer { announce(words) }
  }

  private func announceOpening() {
    let live = session.videos.filter(\.isLive).count
    guard live >= 2, let sound = soundID.flatMap(tile) else { return }
    announce(TileWords.opened(liveCount: live, soundTitle: sound.video.title))
  }
}
