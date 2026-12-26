import AdAstraCore

extension MultiviewModel {
  static let togetherPollSeconds: Double = 0.25
  static let togetherWaitSeconds: Double = 30
  static let togetherLeaveOutSeconds: Double = 10

  /// Waits for the launch files and the players' dates, which a mode needs to line the pictures up, and turns it on
  /// once. A picture whose file, once read, has no landing of the mode's kind with a signed-off time never takes part,
  /// as one whose file is missing. A start that holds its pictures turns on after `togetherLeaveOutSeconds` with the pictures that are
  /// ready, from two. The wait gives up after `togetherWaitSeconds`, when the pictures change, when one goes full
  /// screen, or, for pictures already playing, when the viewer pauses one. A held start plays its pictures then; a
  /// start that plays already leaves them as they are. Nothing starts while the app is in the background.
  func turnOnTogetherWhenReady(mode: TogetherMode = .launch) {
    let pictures = Set(tiles.map(\.id))
    let polls = Int(Self.togetherWaitSeconds / Self.togetherPollSeconds)
    let leaveOutFrom = Int(Self.togetherLeaveOutSeconds / Self.togetherPollSeconds)
    isLiningUp = true
    tasks.append(
      Task { [weak self] in
        defer { self?.isLiningUp = false }
        for poll in 0 ..< polls {
          guard let self, !self.togetherIsSettled(for: pictures, mode: mode, mayLeaveOut: poll >= leaveOutFrom)
          else { return }
          do { try await services.time.sleep(for: Self.togetherPollSeconds) } catch { return }
        }
        self?.releaseHold()
      }
    )
  }

  func releaseHold() {
    guard holdsStart, !isClosed else { return }
    holdsStart = false
    for tile in tiles { tile.releaseHold() }
    guard !together.viewerWantsPlay else { return }
    together.viewerWantsPlay = true
    guard let heard = soundID.flatMap(tile) else { return }
    heard.togglePlayPause()
    heard.liftHeldStill()
  }

  private func togetherIsSettled(for pictures: Set<String>, mode: TogetherMode, mayLeaveOut: Bool) -> Bool {
    if isClosed || together.isOn { return true }
    if isInBackground, !isUnderPlayer { return false }
    guard !isFullScreen, !(hasPausedPicture && !holdsStart), Set(tiles.map(\.id)) == pictures else {
      releaseHold()
      return true
    }
    let waiting = holdsStart ? tiles.filter { !$0.playback.isOver } : tiles
    guard waiting.count >= TogetherChoices.minimum || !holdsStart else {
      releaseHold()
      return true
    }
    let ready = waiting.filter {
      TogetherRules.takesPart($0.video, file: together.file(of: $0.video), mode: mode) && $0.player.currentDate != nil
    }
    let isEveryone = ready.count == waiting.count
    guard ready.count >= TogetherChoices.minimum, isEveryone || (holdsStart && mayLeaveOut) else { return false }
    together.turnOn(mode, leavingOut: Set(pictures).subtracting(ready.map(\.id)))
    refreshControls()
    return true
  }

  /// A picture paused while the app is in the foreground was paused by the viewer: going to the background pauses all.
  private var hasPausedPicture: Bool {
    !isInBackground && tiles.contains { !$0.player.wantsToPlay }
  }
}
