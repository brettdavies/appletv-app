import AdAstraCore

extension MultiviewModel {
  func opensControlsOnDown(_ id: String) -> Bool {
    guard !controls.isOpen, !isFullScreen, let index = session.index(of: id) else { return false }
    return TileLayout.isBottom(index, ofPictures: tiles.count)
  }

  func downPressed(on id: String) {
    guard opensControlsOnDown(id) else { return }
    openControls(.first)
  }

  /// Down from an upper picture goes to the one below it and takes the sound along, so what a line offers is up.
  func upPressed(on id: String) {
    guard !controls.isOpen, !isFullScreen, session.index(of: id) != nil, !opensControlsOnDown(id),
          liveLine != nil || moreLine != nil
    else { return }
    openControls(.first)
  }

  func moved(to id: String) {
    guard !isFullScreen else { return }
    noteActivity()
    guard incoming == nil, session.hear(id) else { return }
    applyToAll()
    refreshControls()
  }

  func focusMoved(to new: MultiviewFocus?) {
    let old = focus
    let wasArmed = isArmed
    focus = new
    guard let new else { return }
    if wasArmed { viewerActed() }
    guard case let .tile(id) = new else {
      isArmed = true
      stopChoosing()
      return
    }
    if !wasArmed {
      if id == soundID { isArmed = true } else { requestFocus(initialFocus) }
    } else if old?.isInControls == true, !stillThere(old), id != soundID {
      requestFocus(.tile(soundID ?? id))
    } else {
      moved(to: id)
    }
  }

  private func stillThere(_ focus: MultiviewFocus?) -> Bool {
    guard controls.isOpen else { return false }
    switch focus {
    case let .row(id)?: return controls.row.contains { $0.id == id }
    case let .button(button)?: return controls.buttons.contains(button)
    default: return false
    }
  }

  func requestFocus(_ target: MultiviewFocus?) {
    guard let target else { return }
    if canCloseControls, backHintTarget == nil, target.isInControls { backHintTarget = target }
    focusSerial += 1
    focusRequest = FocusRequest(target: target, serial: focusSerial)
  }
}
