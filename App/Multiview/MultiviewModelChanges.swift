import AdAstraCore

extension MultiviewModel {
  func perform(_ button: ControlButton) {
    viewerActed()
    guard !selectIsHeld, let tile = soundID.flatMap(tile) else { return }
    holdSelect(for: ControlRules.secondSelectSeconds)
    switch button {
    case .makeLarge:
      session.makeLarge(tile.id)
      syncTiles()
      requestFocus(.tile(tile.id))
    case .remove:
      session.remove(tile.id)
      changed()
    case .watchBroadcast:
      guard let broadcast else { return }
      closeControls()
      onWatch(broadcast)
    case .launchTogether, .landTogether, .liftoff, .landing, .nextMoment: performTogether(button)
    case .tryAgain, .watchLive, .watchFromStart, .playFromStart: performOnPicture(button, tile)
    }
  }

  private func performOnPicture(_ button: ControlButton, _ tile: TileModel) {
    switch button {
    case .tryAgain:
      session.reopen(tile.id)
      tile.retry()
      applyToAll()
    case .watchLive: tile.watchLive()
    case .watchFromStart: tile.watchFromStart()
    case .playFromStart: if tile.phase == .ended { restart(tile) } else { tile.playFromStart() }
    default: return
    }
    acted()
  }

  func add(_ video: Video) {
    viewerActed()
    guard !selectIsHeld else { return }
    if asksWhatToReplace { return chooseReplaced(for: video) }
    guard session.add(video) != .none else { return }
    holdSelect(for: ControlRules.secondSelectSeconds)
    changed()
  }

  func syncTiles() {
    let wanted = session.videos
    let dropped = tiles.filter { tile in !wanted.contains { $0.id == tile.id } }
    for tile in dropped { tile.close() }
    var created: [TileModel] = []
    tiles = wanted.map { video in
      if let existing = tile(video.id) { return existing }
      let new = makeTile(video)
      created.append(new)
      return new
    }
    applyToAll()
    for tile in created { tile.start(plays: !together.isOn) }
    for tile in dropped { together.removed(tile.id) }
    together.added(created)
    refreshControls()
  }

  private func restart(_ tile: TileModel) {
    guard let at = tiles.firstIndex(where: { $0 === tile }) else { return }
    let newest = services.catalog.state.catalog?.videos.first { $0.id == tile.id } ?? tile.video
    tile.close()
    session.replace(tile.id, with: newest)
    let fresh = makeTile(newest)
    tiles[at] = fresh
    applyToAll()
    fresh.start(startsOver: true)
  }

  func changed() {
    syncTiles()
    requestFocus(firstControlFocus())
  }

  func acted() {
    refreshControls()
    if tiles.count > 1 { closeControls() } else { requestFocus(firstControlFocus()) }
  }
}
