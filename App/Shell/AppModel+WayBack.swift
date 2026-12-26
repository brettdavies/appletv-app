import AdAstraCore

extension AppModel {
  /// Where Back from the screen showing leads. A player or split opened from a split goes where that split came from.
  var currentOrigin: Origin {
    switch screen {
    case .player(_, .multiview), .multiview: multiview?.openedFrom ?? .gallery
    case let .player(_, origin): origin
    case .allVideos: .allVideos
    case .search: .search
    case .launchTogether: .launchTogether
    case let .countdown(launchID): .countdown(launchID)
    default: .gallery
    }
  }

  func goBack(to origin: Origin, on videoID: String?) {
    switch origin {
    case .gallery: show(.gallery(focus: videoID.map(GalleryFocus.video)))
    case .allVideos: show(.allVideos(focus: videoID))
    case .search: show(.search(focus: videoID))
    case .launchTogether: show(.launchTogether)
    case .multiview: returnToMultiview()
    case let .countdown(launchID): returnToCountdown(launchID, on: videoID)
    case .leftOpen: reopenWhatWasOpen(on: videoID)
    }
  }

  /// A countdown plays its own broadcast as soon as that is live, so Back from that one leads past it.
  private func returnToCountdown(_ launchID: String, on videoID: String?) {
    let own = services.catalog.state.catalog?.videos.filter { $0.launchID == launchID } ?? []
    if own.contains(where: { $0.isLive || $0.id == videoID }) { return goBack(to: .gallery, on: videoID) }
    show(.countdown(launchID: launchID))
    hold(linkedLaunch: launchID)
  }

  func openSearch() {
    searchOrigin = currentOrigin
    show(.search(focus: nil))
  }

  func leaveSearch() {
    if searchOrigin == .allVideos {
      goBack(to: .allVideos, on: LaunchMenus.searchID)
    } else {
      show(.gallery(focus: .search))
    }
  }

  func leaveSplit() {
    guard let multiview else { return show(.gallery(focus: nil)) }
    goBack(to: multiview.openedFrom, on: multiview.openedWith)
  }

  func splitEnded() {
    let alert = multiview?.endingAlert
    leaveSplit()
    show(alert)
  }

  private static let freshListSeconds: Double = 2

  /// A stream can end before the list says so, and an alert keeps the buttons it opened with. So the list is read again
  /// first, for the recording or what is live next, and the alert is dropped if the viewer has moved on.
  private func show(_ alert: AppAlert?) {
    guard case .hasEnded = alert else { return self.alert = alert }
    // The video that Back led to is already playing.
    if case .player = screen { return }
    let screens = history.count
    let (catalog, time) = (services.catalog, services.time)
    Task { [weak self] in
      let read = Task { await catalog.refresh() }
      let limit = Task {
        try await time.sleep(for: Self.freshListSeconds)
        read.cancel()
      }
      await read.value
      limit.cancel()
      guard let self, history.count == screens else { return }
      self.alert = alert
    }
  }

  func leavePlayer(_ alert: AppAlert?) {
    guard case let .player(model, origin) = screen else { return }
    let isLent = model.isLent
    goBack(to: origin, on: model.video.id)
    if !isLent, let alert { show(alert) }
  }
}
