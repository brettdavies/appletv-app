import AdAstraCore
import Foundation

@MainActor
final class PlaybackFailure: PlayerFeature {
  private let context: any PlayerContext
  private var hasStarted: Bool
  private var triedPlain = false
  private var isFinished = false

  var chrome: PlayerChrome { PlayerChrome() }

  init(context: any PlayerContext) {
    self.context = context
    hasStarted = context.player.state == .playing
  }

  func handle(_ signal: PlayerSignal) {
    guard !isFinished else { return }
    switch signal {
    case .playback(.firstFrame), .playback(.state(.playing)):
      hasStarted = true
    case .tick where context.player.state == .playing:
      hasStarted = true
    case .playback(.failed):
      guard !context.video.isLive, !hasStarted else { return }
      if let plain = plainAddress { tryPlain(plain) } else { leave() }
    default:
      break
    }
  }

  func close() {
    isFinished = true
  }

  private var plainAddress: URL? {
    guard !triedPlain, context.video.captionedStreamURL != nil else { return nil }
    return context.video.streamURL
  }

  private func tryPlain(_ url: URL) {
    triedPlain = true
    let player = context.makePlayer()
    player.isMuted = context.player.isMuted
    player.volume = context.player.volume
    context.swapPlayer(to: player)
    player.load(url, isLive: false)
    player.play()
  }

  private func leave() {
    isFinished = true
    let video = context.video
    context.request(.leavePlayer(alert: context.options.isRetry ? .mayBeGone(video) : .cannotPlay(video)))
  }
}
