import AdAstraCore

extension LaunchTogether {
  func cancelWork() {
    serial += 1
    for job in jobs { job.cancel() }
    jobs = []
    run = nil
    holding = nil
    joining = []
    for tile in tiles { tile.isHeldByTogether = false }
    for list in joinJobs.values { for job in list { job.cancel() } }
    joinJobs = [:]
  }

  func deadline(_ mine: Int, then act: @escaping @MainActor (LaunchTogether) -> Void) -> Task<Void, Never> {
    Task { [weak self] in
      guard let time = self?.services.time else { return }
      do { try await time.sleep(for: Self.holdSeconds) } catch { return }
      guard let self, mine == serial else { return }
      act(self)
    }
  }

  /// Pauses everything, moves each picture to the launch clock `requested` (or the start), and starts all at one host time.
  func begin(clock requested: Double?, plays: Bool = true) {
    let joiners = joining
    cancelWork()
    let mine = serial
    let group = tiles.filter {
      !$0.isLent && $0.phase != .cannotPlay && ($0.phase != .reconnecting || joiners.contains($0.id))
        && zero(of: $0) != nil
    }
    let target = requested ?? TogetherRules.startClock(leadIns: group.compactMap(leadIn(of:)), mode: mode)
    knownClock = target
    var pending: Set<String> = []
    for tile in group {
      if passesEnd(tile, clock: target) {
        if !tile.playback.isOver {
          tile.player.pause()
          tile.endAtItsEnd()
        }
        continue
      }
      if tile.playback.isOver { revive(tile) }
      tile.isHeldByTogether = true
      tile.player.pause()
      pending.insert(tile.id)
    }
    viewerWantsPlay = plays
    guard !pending.isEmpty else { return }
    run = Run(serial: mine, target: target, pending: pending)
    for tile in group where pending.contains(tile.id) {
      jobs.append(Task { [weak self] in await self?.prepare(tile, serial: mine, target: target) })
    }
    jobs.append(deadline(mine) { $0.finish(mine) })
  }

  private func revive(_ tile: TileModel) {
    tile.revive()
    multiview.session.reopen(tile.id)
    multiview.applyToAll()
  }

  private func leadIn(of tile: TileModel) -> Double? {
    guard let zero = zero(of: tile), let date = tile.player.currentDate else { return nil }
    return zero.timeIntervalSince(date) + tile.player.position
  }

  func passesEnd(_ tile: TileModel, clock target: Double) -> Bool {
    guard let zero = zero(of: tile), let date = tile.player.currentDate else { return false }
    let place = TogetherRules.startPlace(
      position: tile.player.position, date: date, target: zero.addingTimeInterval(target)
    )
    return TogetherRules.isPast(place: place, duration: tile.player.duration)
  }

  func prepare(_ tile: TileModel, serial mine: Int, target: Double) async {
    let player = tile.player
    await waitUntilReady(player)
    guard mine == serial, !Task.isCancelled, tile.player === player else { return }
    if passesEnd(tile, clock: target) {
      tile.endAtItsEnd()
      return prepared(tile.id, place: nil, endsHere: true, serial: mine)
    }
    let place = await placeAfterJump(of: tile, at: target)
    guard mine == serial, !Task.isCancelled, tile.player === player else { return }
    prepared(tile.id, place: place, serial: mine)
  }

  func waitUntilReady(_ player: any PlayerControlling) async {
    let events = player.events()
    guard player.seekableRange == nil, player.currentDate == nil else { return }
    for await event in events where event == .ready { return }
  }

  private func prepared(_ id: String, place: Double?, endsHere: Bool = false, serial mine: Int) {
    guard var current = run, current.serial == mine else { return }
    current.pending.remove(id)
    if let place { current.placed[id] = place } else if !endsHere { current.failed.insert(id) }
    run = current
    if current.pending.isEmpty { finish(mine) }
  }

  func finish(_ mine: Int) {
    guard let done = run, done.serial == mine else { return }
    run = nil
    for job in jobs { job.cancel() }
    jobs = []
    for tile in tiles { tile.isHeldByTogether = false }
    for tile in tiles where done.pending.contains(tile.id) || done.failed.contains(tile.id) { tile.handOver() }
    let going = tiles.filter { done.placed[$0.id] != nil }
    guard let lead = leader(among: going) else { return }
    let host = lead.player.hostTime
    for tile in going {
      if tile.phase == .reconnecting { tile.markStarted() }
      if !viewerWantsPlay {
        tile.liftHeldStill()
      } else if tile.isLent {
        tile.player.play()
      } else {
        tile.player.start(at: done.placed[tile.id] ?? 0, hostTime: host + StepKeeper.headStart)
      }
    }
    keeper.started(at: host)
    pendingCheck = true
    refreshReadout()
  }
}
