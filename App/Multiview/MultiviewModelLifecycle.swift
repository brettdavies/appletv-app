import AdAstraCore
import SwiftUI

extension MultiviewModel {
  func openAudioSession() {
    do { try playbackSession.activate() } catch { DebugLog.write("audio session: \(error.localizedDescription)") }
    playbackSession.resumeAfterInterruption(
      wantsToPlay: { [weak self] in self?.tiles.contains { $0.player.wantsToPlay } ?? false },
      resume: { [weak self] in
        guard let self else { return }
        if together.isOn { return together.resumeAfterInterruption() }
        for tile in tiles where !tile.playback.isOver && tile.player.wantsToPlay { tile.player.play() }
      },
      pause: { [weak self] in
        for tile in self?.tiles ?? [] where tile.player.state != .playing { tile.player.pause() }
      }
    )
  }

  func watchCatalog() {
    let events = services.catalog.events()
    tasks.append(
      Task { [weak self] in
        for await event in events { self?.catalogEvent(event) }
      }
    )
  }

  func runTicks() {
    tasks.append(
      Task { [weak self] in
        while !Task.isCancelled {
          guard let time = self?.services.time else { return }
          do { try await time.sleep(for: 1) } catch { return }
          self?.tick()
        }
      }
    )
  }

  func scenePhaseChanged(_ phase: ScenePhase) {
    guard phase == .background, !isInBackground, !isClosed else { return }
    isInBackground = true
    for tile in tiles { tile.pauseForBackground() }
    together.backgrounded()
  }

  func resume() {
    guard isInBackground, !isUnderPlayer, !isClosed else { return }
    isInBackground = false
    for tile in tiles { tile.resumeFromBackground(plays: !together.isOn) }
    together.resumeAfterInterruption()
    noteActivity()
  }

  func hasLive(in catalog: Catalog, now: Date) -> Bool {
    tiles.contains { $0.video.isLive && !$0.playback.isOver && OpeningRules.isLive($0.id, in: catalog, now: now) }
  }

  private func catalogEvent(_ event: CatalogEvent) {
    switch event {
    case let .ended(videos):
      for tile in tiles where videos.contains(where: { $0.id == tile.id }) { tile.catalogEnded() }
      clearLine(of: videos)
    case let .wentLive(videos):
      wentLive(videos)
    case let .removed(videos):
      for tile in tiles where videos.contains(where: { $0.id == tile.id }) { tile.apply(tile.playback.removed()) }
      clearLine(of: videos)
    }
    refreshLive()
    refreshControls()
  }

  private func wentLive(_ videos: [Video]) {
    guard !isFullScreen, !isClosed else { return }
    let showing = Set(tiles.map(\.id))
    guard let newest = ControlRules.newest(videos.filter { !showing.contains($0.id) }) else { return }
    guard !controls.isOpen else { return announce(TileWords.isLive(newest.shortName)) }
    liveLine = LiveLine(
      videoID: newest.id, title: newest.shortName, canAdd: !together.isOn && tiles.count < TileLayout.maxPictures
    )
    if let liveWords { announce(liveWords) }
    lineTimer?.cancel()
    if !holdsTimers() { lineTimer = timer(ControlRules.lineSeconds) { $0.liveLine = nil } }
  }

  /// A line kept up for VoiceOver, or a choice of picture, would go on offering a broadcast that is over.
  private func clearLine(of videos: [Video]) {
    if videos.contains(where: { $0.id == liveLine?.videoID }) { liveLine = nil }
    if videos.contains(where: { $0.id == incoming?.id }) {
      incoming = nil
      requestFocus(soundID.map(MultiviewFocus.tile))
    }
  }

  private func refreshLive() {
    guard let catalog = services.catalog.state.catalog else { return }
    session.update(live: OpeningRules.liveVideos(in: catalog, now: services.time.now))
  }

  private func tick() {
    guard !isInBackground, !isClosed else { return }
    let now = services.time.now
    for tile in tiles { tile.tick(now: now) }
    together.tick()
    if controls.isOpen { refreshControls() }
  }
}
