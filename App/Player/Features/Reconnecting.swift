import AdAstraCore
import Foundation
import SwiftUI

@MainActor
final class Reconnecting: PlayerFeature {
  static let attemptLimit = 20
  static let refreshGap = 10
  #if DEBUG
  static let showsReadout = ProcessInfo.processInfo.environment["PLAYBACK_READOUT"] != nil
  static var speed = ProcessInfo.processInfo.environment["RECONNECT_SPEED"].flatMap(Int.init).map { max(1, $0) } ?? 1
  #endif

  let context: any PlayerContext
  let display = ReconnectingDisplay()
  var reconnector = Reconnector()
  var address: StreamAddress
  var opened: Video
  var spot: ResumeSpot
  var attempt: Task<Void, Never>?
  var candidate: (any PlayerControlling)?
  var attemptID = 0
  var attemptAge = 0
  var isFirstTry = true
  var isFinished = false
  private var clock = 0
  private var lastRefresh: Int?
  private var hasStarted: Bool
  private var isHeld = false
  private var isDropping = false
  private var catalogEnded = false
  private var isRemoved = false

  private lazy var overlayView: AnyView = .init(ReconnectingOverlay(display: display))
  private lazy var coverView: AnyView = .init(ReconnectingCover(display: display) { [weak self] in self?.leave(nil) })

  private var wakeReason: String { "reconnecting.\(context.video.id)" }
  private var isLive: Bool { context.video.isLive }
  private var ownsFailures: Bool { isLive || hasStarted }

  var chrome: PlayerChrome {
    var chrome = PlayerChrome()
    switch reconnector.phase {
    case .trying: chrome.overlay = overlayView
    case .longTrying: chrome.cover = coverView
    case .watching, .gaveUp: break
    }
    #if DEBUG
    if Self.showsReadout, chrome.overlay == nil { chrome.overlay = overlayView }
    #endif
    return chrome
  }

  init(context: any PlayerContext) {
    self.context = context
    hasStarted = context.player.state == .playing
    opened = context.video
    address = context.options.address
    spot = ResumeSpot(sampling: context.player, isLive: context.video.isLive)
    spot.wantsToPlay = true
    display.title = context.video.title
    display.leaveLabel = context.fromMultiview ? "Back to Multiview" : "Go Back"
  }

  func handle(_ signal: PlayerSignal) {
    guard !isFinished else { return }
    switch signal {
    case let .playback(event): handlePlayback(event)
    case .tick: tick()
    case .userMoved: reconnector.userMoved()
    case .background:
      isHeld = true
      if !isLive, !context.fromMultiview { spot.wantsToPlay = false }
      cancelAttempt()
    case .foreground:
      isHeld = false
      if reconnector.isDown { startAttempt() }
    case let .catalog(event): handleCatalog(event)
    default: break
    }
  }

  func close() {
    isFinished = true
    stop()
  }

  func leave(_ alert: AppAlert?) {
    guard !isFinished else { return }
    isFinished = true
    stop()
    context.request(.leavePlayer(alert: alert))
  }

  func leaveEnded() {
    leave(isLive ? .hasEnded(context.video) : nil)
  }

  func recovered() {
    guard reconnector.isDown else { return }
    reconnector.returned()
    cancelAttempt()
    isFirstTry = true
    WakeLock.shared.remove(wakeReason)
    syncDisplay()
    if isDropping {
      isDropping = false
      Announcer.post("\(context.video.title) is back.")
    }
  }

  func refreshCatalog() async {
    let refresh: @MainActor () async -> Void = context.services.catalog.refresh
    await refresh()
  }

  private func stop() {
    cancelAttempt()
    WakeLock.shared.remove(wakeReason)
    display.mode = .hidden
  }

  private func syncDisplay() {
    switch reconnector.phase {
    case .trying: display.mode = .dimmed
    case .longTrying: display.mode = .dark
    case .watching, .gaveUp: display.mode = .hidden
    }
  }

  private func handlePlayback(_ event: PlaybackEvent) {
    switch event {
    case .firstFrame, .state(.playing):
      hasStarted = true
      recovered()
    case let .failed(message):
      display.failures += 1
      address.failed(
        on: opened, beforeStart: !hasStarted, closedByRedirect: message == StreamPlayer.redirectFailure
      )
      guard ownsFailures else { return }
      playbackStopped(failed: true)
      act(on: reconnector.itemFailed())
    case .stalled, .state(.waiting):
      playbackStopped()
    case .ended:
      leaveEnded()
    case .ready, .resumed, .state(.paused):
      break
    }
  }

  private func handleCatalog(_ event: CatalogEvent) {
    if case let .removed(videos) = event, videos.contains(where: { $0.id == context.video.id }) {
      isRemoved = true
      return act(on: .none)
    }
    guard isLive, case let .ended(videos) = event, videos.contains(where: { $0.id == context.video.id }) else { return }
    catalogEnded = true
    if isStopped { leaveEnded() }
  }

  private func tick() {
    clock += 1
    let player = context.player
    if player.state == .playing { hasStarted = true }
    if !reconnector.isDown, player.state != .waiting { spot = ResumeSpot(sampling: player, isLive: isLive) }
    let isWaiting = ownsFailures && player.state == .waiting
    if isWaiting { playbackStopped() }
    #if DEBUG
    if hasStarted { addTicks(isWaiting: isWaiting) }
    #endif
    let step = reconnector.tick(isWaiting: isWaiting, isHeld: isHeld)
    if reconnector.isDown {
      attemptAge += 1
      display.secondsDown = reconnector.secondsDown
    }
    act(on: step)
  }

  #if DEBUG
  private func addTicks(isWaiting: Bool) {
    for _ in 1 ..< Self.speed {
      act(on: reconnector.tick(isWaiting: isWaiting, isHeld: isHeld))
      if reconnector.isDown { display.secondsDown = reconnector.secondsDown }
    }
  }
  #endif

  private func act(on step: Reconnector.Step) {
    guard !isFinished else { return }
    if isRemoved, reconnector.isDown { return leave(.couldNotReconnect(context.video)) }
    defer { syncDisplay() }
    if reconnector.isDown { beginDrop() }
    switch step {
    case .none:
      break
    case .attempt:
      startAttempt()
    case .giveUp:
      leave(.couldNotReconnect(context.video))
    }
  }

  private func beginDrop() {
    guard !isDropping else { return }
    isDropping = true
    display.secondsDown = reconnector.secondsDown
    display.lostAt = context.services.time.now
    WakeLock.shared.add(wakeReason)
    Announcer.post("\(context.video.title) stopped. Reconnecting.")
  }

  private var isStopped: Bool {
    reconnector.isDown || (context.player.state == .waiting && !isBehind)
  }

  private func playbackStopped(failed: Bool = false) {
    guard isLive else { return }
    if catalogEnded, failed || isStopped { return leaveEnded() }
    guard lastRefresh.map({ clock - $0 >= Self.refreshGap }) ?? true else { return }
    lastRefresh = clock
    Task { [weak self] in await self?.refreshCatalog() }
  }
}
