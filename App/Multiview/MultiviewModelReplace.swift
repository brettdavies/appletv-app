import AdAstraCore

/// With every space taken, a video from the row waits while the viewer chooses the picture it replaces. Moving between
/// the pictures leaves the sound where it is until then.
extension MultiviewModel {
  var asksWhatToReplace: Bool {
    tiles.count >= TileLayout.maxPictures && soundID.flatMap(tile)?.playback.isOver == false
  }

  var outlinedID: String? {
    if incoming != nil, case let .tile(id) = focus { id } else { soundID }
  }

  func chooseReplaced(for video: Video) {
    guard session.index(of: video.id) == nil else { return }
    holdSelect(for: ControlRules.secondSelectSeconds)
    incoming = video
    refreshControls()
    announce(ControlRules.chooseReplaced)
    requestFocus(soundID.map(MultiviewFocus.tile))
  }

  func replace(_ id: String, with video: Video) {
    incoming = nil
    guard session.add(video, replacing: id) != .none else { return refreshControls() }
    holdSelect(for: ControlRules.secondSelectSeconds)
    changed()
  }

  func stopChoosing() {
    guard incoming != nil else { return }
    incoming = nil
    refreshControls()
  }
}
