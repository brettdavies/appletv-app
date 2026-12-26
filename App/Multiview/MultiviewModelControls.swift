import AdAstraCore

extension MultiviewModel {
  enum OpenFocus { case first, afterPress }

  struct PlayerReturn {
    let video: Video
    let origin: Origin
    let startAt: Double?
  }

  func openAtStart() {
    if tiles.count < 2 { openControls(.first) } else { requestFocus(soundID.map(MultiviewFocus.tile)) }
  }

  func openControls(_ how: OpenFocus) {
    guard !isClosed, !isFullScreen, !controls.isOpen else { return }
    controlsLead = liveLine?.videoID
    liveLine = nil
    lineTimer?.cancel()
    selectHold = nil
    controls.isOpen = true
    refreshControls()
    noteActivity()
    let leadsToBroadcast = controlsLead != nil && controls.buttons.contains(.watchBroadcast)
    let first = leadsToBroadcast ? .button(.watchBroadcast) : firstControlFocus()
    requestFocus(how == .first ? first : pressFocus())
    if how == .afterPress, let title = soundID.flatMap(tile)?.video.title { announce(TileWords.controlsFor(title)) }
  }

  var quietsOutline: Bool { (isIdle && !holdsTitles) || focus?.isInControls == true }

  var canCloseControls: Bool { controls.isOpen && tiles.count > 1 }

  func closeControls() {
    guard canCloseControls else { return }
    controls.isOpen = false
    let wasChoosing = incoming != nil
    incoming = nil
    backHintTarget = nil
    controlsLead = nil
    refreshControls()
    noteActivity()
    if wasChoosing || focus?.isInControls ?? true { requestFocus(soundID.map(MultiviewFocus.tile)) }
  }

  func closeControlsByTimer() {
    guard canCloseControls else { return }
    closeControls()
    holdSelect(for: ControlRules.lateSelectSeconds)
  }

  func holdSelect(for seconds: Double) {
    selectHold = (services.time.now, seconds)
  }

  /// The app's clock can be set back, so a hold that starts in the future is over.
  var selectIsHeld: Bool {
    selectHold.map { (0 ..< $0.seconds).contains(services.time.now.timeIntervalSince($0.since)) } ?? false
  }

  /// Answers a Back meant for the controls: one that arrives just after they closed by themselves does nothing.
  func closeControlsOnBack() -> Bool {
    guard canCloseControls else { return tiles.count > 1 && selectIsHeld }
    if let incoming {
      stopChoosing()
      requestFocus(controls.row.contains(incoming) ? .row(incoming.id) : firstControlFocus())
      return true
    }
    closeControls()
    selectHold = nil
    return true
  }

  func returnToPlayer() -> PlayerReturn? {
    guard tiles.count == 1, cameFromPlayer, let tile = tiles.first else { return nil }
    let place = tile.video.isLive ? nil : tile.player.position
    return PlayerReturn(video: tile.video, origin: openedFrom, startAt: place.flatMap { $0 > 0 ? $0 : nil })
  }

  func pressed(_ id: String) -> Bool {
    viewerActed()
    guard let tile = tile(id), !selectIsHeld else { return false }
    if let incoming {
      replace(id, with: incoming)
      return false
    }
    if session.hear(id) { applyToAll() }
    if selectOpensFullScreen(tile) { return true }
    if controls.isOpen {
      refreshControls()
      announce(TileWords.controlsFor(tile.video.title))
      requestFocus(pressFocus())
    } else {
      openControls(.afterPress)
    }
    holdSelect(for: ControlRules.secondSelectSeconds)
    return false
  }

  func selectOpensFullScreen(_ tile: TileModel) -> Bool {
    ControlRules.selectOpensFullScreen(tile.phase, controlsOpen: controls.isOpen, pictures: tiles.count)
  }

  /// Whether the drawn and spoken "Full Screen" may name Select on this picture. It stays out of sight while a Together
  /// start lines up, because going full screen gives that up.
  func promisesFullScreen(_ tile: TileModel) -> Bool {
    selectOpensFullScreen(tile) && !isLiningUp
  }

  func showControls(for id: String) {
    guard tile(id) != nil, !isFullScreen else { return }
    if session.hear(id) { applyToAll() }
    openControls(.first)
  }

  func refreshControls() {
    var next = ControlsState(isOpen: controls.isOpen)
    if let tile = soundID.flatMap(tile), let index = session.index(of: tile.id) {
      let picture = tile.soundPicture(canPlayFromStart: canPlayFromStart(tile))
      let replaces = ControlRules.replaces(picture, ofPictures: tiles.count)
      next.subjectID = incoming == nil ? tile.id : nil
      next.title = incoming == nil ? tile.video.title : ControlRules.chooseReplaced
      next.buttons = ControlRules.buttons(
        for: picture, at: index, of: tiles.count, together: together.controls, canLaunch: together.canLaunch,
        canLand: together.canLand, hasBroadcast: broadcast != nil
      )
      next.replaces = replaces
      next.heading = ControlRules.heading(replacing: picture.isOver ? tile.video.shortName : nil, isFull: replaces)
      if controls.isOpen { next.row = rowVideos() }
    }
    if !next.isOpen { together.releaseRowFiles() }
    if next != controls { controls = next }
    if !canCloseControls, backHintTarget != nil { backHintTarget = nil }
  }

  var initialFocus: MultiviewFocus? {
    controls.isOpen ? firstControlFocus() : soundID.map(MultiviewFocus.tile)
  }

  func firstControlFocus() -> MultiviewFocus? {
    resolve(ControlRules.firstFocus(rowIsEmpty: controls.row.isEmpty, buttons: controls.buttons))
      ?? soundID.map(MultiviewFocus.tile)
  }

  func pressFocus() -> MultiviewFocus? {
    let target = ControlRules.targetAfterPress(on: controls.buttons)
    if target == .row, controls.row.isEmpty { return firstControlFocus() }
    return resolve(target)
  }

  private func resolve(_ target: ControlTarget?) -> MultiviewFocus? {
    switch target {
    case let .button(button)?: .button(button)
    case .row?: controls.row.first.map { .row($0.id) }
    case nil: nil
    }
  }

  private func canPlayFromStart(_ tile: TileModel) -> Bool {
    guard tile.video.isLive else { return true }
    guard let newest = services.catalog.state.catalog?.videos.first(where: { $0.id == tile.id }) else { return false }
    return newest.state == .ended && newest.streamURL != nil
  }
}
