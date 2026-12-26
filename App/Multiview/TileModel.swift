import AdAstraCore
import Foundation
import Observation

enum TileReport {
  case shown
  case stalled
  case outcome(TileOutcome)
  case replaced
}

@MainActor @Observable
final class TileModel: Identifiable {
  static let spinnerAfterSeconds: Double = 2
  static let returnedPlaceDelay: Double = 300

  let video: Video
  private(set) var player: any PlayerControlling
  var playback: TilePlayback
  private(set) var showsPicture = false
  private(set) var covers = 0
  private(set) var showsSpinner = false
  private(set) var isAttached = true
  private(set) var swaps = 0
  private(set) var isBehind = false
  let readout = TileReadout()

  nonisolated var id: String { video.id }
  var behind: String? { readout.behind }
  var headsUp: String? { readout.headsUp }
  var holdsTitle: Bool { readout.holdsTitle }
  var phase: TilePhase { playback.phase }
  var isLent: Bool { playback.isLent }
  var isCovered: Bool { covers > 0 }
  var wakeReason: String { "multiview.\(video.id)" }

  @ObservationIgnored let services: AppServices
  @ObservationIgnored var opened: Video
  @ObservationIgnored var spot: ResumeSpot
  @ObservationIgnored var attempt: Task<Void, Never>?
  @ObservationIgnored var candidate: (any PlayerControlling)?
  @ObservationIgnored var attemptID = 0
  @ObservationIgnored var attemptAge = 0
  @ObservationIgnored var isFirstTry = true
  @ObservationIgnored var isClosed = false
  @ObservationIgnored var wasPlayingBeforeBackground = false
  @ObservationIgnored var isTogether = false
  @ObservationIgnored var isHeldByTogether = false
  @ObservationIgnored var isHoldingStill = false
  @ObservationIgnored let report: @MainActor (TileModel, TileReport) -> Void
  @ObservationIgnored let keeper: PlaceKeeper?
  @ObservationIgnored private var events: Task<Void, Never>?
  @ObservationIgnored private var spinner: Task<Void, Never>?
  @ObservationIgnored private var requestedLaunch: String?
  @ObservationIgnored private var isReady = false
  @ObservationIgnored private var hasShown = false

  init(
    video: Video, player: any PlayerControlling, services: AppServices,
    report: @escaping @MainActor (TileModel, TileReport) -> Void
  ) {
    self.video = video
    self.player = player
    self.services = services
    self.report = report
    opened = video
    playback = TilePlayback(isLive: video.isLive)
    var firstSpot = ResumeSpot(sampling: player, isLive: video.isLive)
    firstSpot.wantsToPlay = true
    spot = firstSpot
    keeper = video.isLive ? nil : PlaceKeeper(places: services.savedPlaces, videoID: video.id)
  }

  func start(startsOver: Bool = false, plays: Bool = true) {
    guard let url = playback.address.url(for: video) else { return apply(playback.addressClosed()) }
    watchEvents()
    requestLaunchFile()
    player.load(url, isLive: video.isLive)
    if plays { play(startsOver: startsOver) }
    spinner = Task { [weak self] in
      guard let time = self?.services.time else { return }
      do { try await time.sleep(for: Self.spinnerAfterSeconds) } catch { return }
      self?.spinnerDue()
    }
  }

  func play(startsOver: Bool = false) {
    player.play()
    guard !startsOver, !video.isLive, let place = services.savedPlaces.place(for: video.id), place > 0 else { return }
    continueAt(place)
  }

  func continueAt(_ seconds: Double) {
    spot.position = seconds
    Task { _ = await player.seek(to: seconds, tolerance: 0) }
  }

  func close() {
    guard !isClosed else { return }
    isClosed = true
    saveNow()
    cancelAttempt()
    events?.cancel()
    spinner?.cancel()
    WakeLock.shared.remove(wakeReason)
    if let requestedLaunch { services.launches.release(launch: requestedLaunch) }
    requestedLaunch = nil
    player.close()
  }

  func configure(hasSound: Bool, maximumHeight: Int?, buffer: Double) {
    player.isMuted = !hasSound
    player.waitsToMinimizeStalling = !isTogether || isLent
    player.hasHighNetworkPriority = hasSound
    player.maximumHeight = maximumHeight
    player.forwardBuffer = buffer
  }

  func pictureChanged(_ ready: Bool) {
    isReady = ready
    showPicture()
  }

  func cover(_ on: Bool) {
    covers = max(0, covers + (on ? 1 : -1))
    showPicture()
  }

  private func showPicture() {
    showsPicture = isReady && isAttached && !isCovered
    guard showsPicture else { return }
    showsSpinner = false
    guard !hasShown else { return }
    hasShown = true
    report(self, .shown)
  }

  func setAttached(_ attached: Bool) {
    isAttached = attached
    if !attached { showsPicture = false }
  }

  func togglePlayPause() {
    guard phase == .playing || phase == .opening else { return }
    if player.wantsToPlay { player.pause() } else { player.play() }
  }

  func tick(now: Date) {
    guard !isClosed, !playback.isOver else { return }
    if !playback.isLent, playback.phase != .reconnecting, player.state != .waiting {
      spot = ResumeSpot(sampling: player, isLive: video.isLive)
    }
    apply(playback.tick(isWaiting: player.state == .waiting, holds: isHeldByTogether))
    if playback.phase == .reconnecting { attemptAge += 1 }
    if !playback.isLent, player.state == .playing {
      keeper?.tick(elapsed: 1, position: player.position, duration: player.duration)
    }
    refreshWords(now: now)
  }

  func catalogEnded() {
    apply(playback.catalogEnded(isStopped: player.state == .waiting && behind == nil))
  }

  func saveNow() {
    keeper?.saveNow(position: player.position, duration: player.duration)
  }

  func apply(_ outcome: TileOutcome) {
    guard !isClosed else { return }
    switch outcome {
    case .none:
      return
    case .attempt:
      WakeLock.shared.add(wakeReason)
      startAttempt()
    case .recovered, .ended, .cannotPlay:
      cancelAttempt()
      WakeLock.shared.remove(wakeReason)
      if !playback.isRelapsing { isFirstTry = true }
      if outcome != .recovered { showsSpinner = false }
    }
    report(self, .outcome(outcome))
  }

  func watchEvents() {
    events?.cancel()
    let stream = player.events()
    let watched = player
    events = Task { [weak self] in
      for await event in stream { self?.handle(event, from: watched) }
    }
  }

  func adopt(_ new: any PlayerControlling) {
    let old = player
    new.waitsToMinimizeStalling = !isTogether || isLent
    player = new
    swaps += 1
    playback.replaced()
    watchEvents()
    old.close()
  }

  private func handle(_ event: PlaybackEvent, from watched: any PlayerControlling) {
    guard !isClosed, watched === player else { return }
    switch event {
    case .firstFrame, .state(.playing):
      apply(playback.started())
      if phase == .playing { liftHeldStill() }
    case let .failed(message):
      apply(playback.failed(on: opened, closedByRedirect: message == StreamPlayer.redirectFailure))
    case .stalled:
      if !playback.isLent { report(self, .stalled) }
    case .ended:
      apply(playback.ended())
    case .ready, .resumed, .state:
      break
    }
  }

  private func spinnerDue() {
    guard !showsPicture, !playback.isOver else { return }
    showsSpinner = true
  }

  private var launchWords: LaunchWords { services.launchWords(for: video.launchID) }

  private func requestLaunchFile() {
    guard let id = video.launchID, let url = services.catalog.state.catalog?.launchFileURL(of: video) else { return }
    services.launches.request(launch: id, at: url)
    requestedLaunch = id
  }

  private func refreshWords(now: Date) {
    guard video.isLive else {
      let words = TileWords.progress(position: player.position, duration: player.duration)
      return readout.update(behind: nil, headsUp: nil, holdsTitle: false, progress: words)
    }
    let seconds = LiveEdge.secondsBehind(position: player.position, seekable: player.seekableRange)
    let label = LiveEdge.label(secondsBehind: seconds)
    if isBehind != (label != nil) { isBehind = label != nil }
    let file = video.launchID.flatMap { services.launches.launchFile($0) }
    let picture = player.currentDate ?? now
    readout.update(
      behind: label, headsUp: HeadsUp.label(file: file, pictureDate: picture, now: now, words: launchWords),
      holdsTitle: TitleHold.holds(file: file, pictureDate: picture, now: now), progress: nil
    )
  }
}
