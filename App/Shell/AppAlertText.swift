import AdAstraCore

extension AppAlert {
  var title: String {
    switch self {
    case .couldNotReconnect: "Couldn't Reconnect"
    case .cannotPlay, .mayBeGone: "This Video Can't Play"
    case .linkIsGone(.countdown): "Countdown Not Available"
    case .linkIsGone: "Video Not Available"
    case let .hasEnded(video): "\(video.shortName) has ended"
    }
  }

  var message: String? {
    switch self {
    case let .couldNotReconnect(video): "\(video.title) isn't coming back yet."
    case let .cannotPlay(video): "\(video.title) can't be played right now."
    case let .mayBeGone(video): "\(video.title) may have been taken down."
    case .linkIsGone(.countdown): "This countdown isn't available any more."
    case .linkIsGone: "This video isn't available any more."
    case .hasEnded: nil
    }
  }
}

struct AlertAction {
  let title: String
  var message: String?
  let request: AppRequest
}

extension AppModel {
  func message(of alert: AppAlert) -> String? {
    let words = [alert.message, next(after: alert)?.message].compactMap(\.self)
    return words.isEmpty ? nil : words.joined(separator: " ")
  }

  /// The alert's first button. The other one, and Back, stay on the screen behind it.
  func next(after alert: AppAlert) -> AlertAction? {
    switch alert {
    case let .couldNotReconnect(video): tryAgain(video)
    case let .cannotPlay(video): tryAgain(video)
    case let .mayBeGone(video): nextVideo(after: video) ?? tryAgain(video)
    case .linkIsGone: AlertAction(title: "All Videos", request: .allVideos)
    case let .hasEnded(video): next(afterTheEndOf: video)
    }
  }

  private func tryAgain(_ video: Video) -> AlertAction {
    AlertAction(title: "Try Again", request: .watch(video, WatchOptions(isRetry: true)))
  }

  /// With pictures behind the alert there is something to watch already, so only the live broadcast or the recording of
  /// the ended one is worth a button, and not a second set of pictures.
  private func next(afterTheEndOf video: Video) -> AlertAction? {
    guard let catalog = services.catalog.state.catalog else { return nil }
    let hasPictures = if case .multiview = screen { true } else { false }
    let live = OpeningRules.liveVideos(in: catalog, now: services.time.now).filter { $0.id != video.id }
    if !(hasPictures && live.count > 1), let request = AppRequest.watchLive(live) {
      let words = live.count == 1 ? "\(live[0].shortName) is live." : "\(live.count) broadcasts are live."
      return AlertAction(title: ControlButton.watchLive.title, message: words, request: request)
    }
    if let newest = catalog.videos.first(where: { $0.id == video.id }), newest.state == .ended, newest.streamURL != nil {
      let title = InfoActions.title(for: .fromStart)
      return AlertAction(title: title, request: .watch(newest, WatchOptions(startAt: 0)))
    }
    return hasPictures ? nil : nextVideo(after: video)
  }

  /// The one after it in the list, or the newest when it is the last or not in the list.
  private func nextVideo(after video: Video) -> AlertAction? {
    guard let catalog = services.catalog.state.catalog else { return nil }
    let list = VideoList.videos(in: catalog, filters: services.preferences.filters, now: services.time.now)
    let later = list.firstIndex { $0.id == video.id }.map { list[($0 + 1)...] } ?? []
    guard let next = later.first ?? list.first(where: { $0.id != video.id }) else { return nil }
    return AlertAction(
      title: "Watch Next Video", message: "Next is \(next.shortName).", request: .watch(next, WatchOptions())
    )
  }
}
