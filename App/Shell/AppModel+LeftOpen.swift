import AdAstraCore

/// What a broadcast that began while the app was away took the place of.
enum LeftOpen {
  struct Pictures {
    let videos: [Video]
    let soundID: String?
    let places: [String: Double]
    let openedFrom: Origin
    let openedWith: String?
  }

  case page(Screen)
  case video(MultiviewModel.PlayerReturn)
  case pictures(Pictures)
}

extension AppModel {
  /// Starts what is live after a return to the app. Back from it leads to what was open.
  func startLive(_ opening: Opening) {
    let recordings = recordingsInSplit
    if case let .player(video) = opening, !recordings.isEmpty {
      multiview?.resume()
      return openOverSplit(video, options: WatchOptions(), showsStill: true)
    }
    let origin = keepWhatIsOpen(recordings)
    switch opening {
    case .gallery: break
    case let .player(video): open(video, options: WatchOptions(), origin: origin, showsStill: true)
    case let .multiview(videos): showMultiview(.live(soundOn: videos[0].id), from: origin)
    }
  }

  func reopenWhatWasOpen(on videoID: String?) {
    guard let open = leftOpen else { return goBack(to: .gallery, on: videoID) }
    leftOpen = nil
    switch open {
    case let .page(screen): show(screen)
    case let .video(back): returnToVideo(back)
    case let .pictures(pictures): reopen(pictures)
    }
  }

  func playerReturn(of model: PlayerModel, to origin: Origin) -> MultiviewModel.PlayerReturn {
    let position = model.player.position
    return MultiviewModel.PlayerReturn(video: model.video, origin: origin, startAt: position > 0 ? position : nil)
  }

  private var recordingsInSplit: [TileModel] {
    multiview?.tiles.filter { !$0.video.isLive && !$0.playback.isOver } ?? []
  }

  /// The Together page and the countdown are their own way back. So is the page that started the pictures on screen.
  private func keepWhatIsOpen(_ recordings: [TileModel]) -> Origin {
    switch screen {
    case .multiview, .player(_, .multiview):
      guard let split = multiview, split.openedFrom != .launchTogether, !recordings.isEmpty else { return currentOrigin }
      leftOpen = .pictures(
        LeftOpen.Pictures(
          videos: recordings.map(\.video), soundID: split.soundID,
          places: Dictionary(recordings.map { ($0.id, $0.player.position) }, uniquingKeysWith: { first, _ in first }),
          openedFrom: split.openedFrom, openedWith: split.openedWith
        )
      )
    case let .player(model, origin) where !model.video.isLive: leftOpen = .video(playerReturn(of: model, to: origin))
    case .gallery, .allVideos, .search:
      // A page on its way out can still report its focus.
      leftOpen = .page(placeOnPage.flatMap { $0.name == screen.name ? $0 : nil } ?? screen)
    case .settings: leftOpen = .page(screen)
    case .player, .countdown, .launchTogether, .opening, .trouble: return currentOrigin
    }
    return .leftOpen
  }

  private func reopen(_ pictures: LeftOpen.Pictures) {
    var session = chosenSession(pictures.videos)
    if let id = pictures.soundID { session.hear(id) }
    present(session, as: .live(soundOn: session.soundID), from: pictures.openedFrom)
    multiview?.openedWith = pictures.openedWith
    for (id, place) in pictures.places where place > 0 { multiview?.tile(id)?.continueAt(place) }
  }
}
