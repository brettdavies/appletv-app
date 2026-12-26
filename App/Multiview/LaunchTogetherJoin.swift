import AdAstraCore

extension LaunchTogether {
  func stalled(_ tile: TileModel) {
    guard isOn else { return }
    guard run == nil, holding == nil, joining.isEmpty, viewerWantsPlay, !multiview.isFullScreen,
          members.contains(where: { $0 === tile })
    else {
      pendingCheck = true
      return
    }
    cancelWork()
    let mine = serial
    holding = tile.id
    for member in members {
      member.isHeldByTogether = true
      member.player.pause()
    }
    jobs.append(Task { [weak self] in await self?.probe(tile, serial: mine) })
    jobs.append(deadline(mine) { $0.release(mine, handsOver: true) })
  }

  private func probe(_ tile: TileModel, serial mine: Int) async {
    let player = tile.player
    while mine == serial, !Task.isCancelled {
      let ready = await player.preroll()
      guard mine == serial, !Task.isCancelled else { return }
      if ready { return release(mine, handsOver: false) }
      do { try await services.time.sleep(for: 1) } catch { return }
    }
  }

  private func release(_ mine: Int, handsOver: Bool) {
    guard mine == serial, let id = holding else { return }
    holding = nil
    for job in jobs { job.cancel() }
    jobs = []
    for member in tiles where !joining.contains(member.id) { member.isHeldByTogether = false }
    var going = members
    if handsOver, let tile = tile(id) {
      tile.handOver()
      going.removeAll { $0.id == id }
    }
    if viewerWantsPlay { resumeAfterPause(going) }
  }

  func added(_ new: [TileModel]) {
    guard isOn else { return }
    for tile in new { join(tile) }
  }

  func joined(_ tile: TileModel) {
    guard isOn else { return }
    join(tile)
  }

  /// A picture that arrives while a start is being prepared is prepared with it; otherwise it follows the others.
  func join(_ tile: TileModel) {
    endJoin(tile.id)
    tile.isHeldByTogether = true
    tile.player.pause()
    if var current = run {
      current.pending.insert(tile.id)
      current.placed[tile.id] = nil
      current.failed.remove(tile.id)
      run = current
      jobs.append(Task { [weak self] in await self?.prepare(tile, serial: current.serial, target: current.target) })
      return
    }
    let mine = serial
    joining.insert(tile.id)
    if holding == tile.id { release(mine, handsOver: false) }
    joinJobs[tile.id] = [
      Task { [weak self] in await self?.runJoin(tile, serial: mine) },
      deadline(mine) { $0.joinExpired(tile, serial: mine) },
    ]
  }

  private func endJoin(_ id: String) {
    for job in joinJobs[id] ?? [] { job.cancel() }
    joinJobs[id] = nil
  }

  private func runJoin(_ tile: TileModel, serial mine: Int) async {
    await waitUntilReady(tile.player)
    guard isJoining(tile, serial: mine) else { return }
    let lift = coverWhileMapping(tile)
    defer { lift() }
    _ = await mappedZero(of: tile)
    guard isJoining(tile, serial: mine) else { return }
    guard let now = leader(among: members).flatMap(clock(of:)) ?? knownClock else { return finishJoin(tile, place: nil) }
    let target = now + (viewerWantsPlay ? Self.joinLeadSeconds : 0)
    if passesEnd(tile, clock: target) { return finishJoin(tile, place: nil, endsHere: true) }
    let place = await placeAfterJump(of: tile, at: target)
    guard mine == serial, !Task.isCancelled else { return }
    finishJoin(tile, place: place)
  }

  private func isJoining(_ tile: TileModel, serial mine: Int) -> Bool {
    mine == serial && !Task.isCancelled && joining.contains(tile.id)
  }

  private func joinExpired(_ tile: TileModel, serial mine: Int) {
    guard mine == serial, joining.contains(tile.id) else { return }
    finishJoin(tile, place: nil)
  }

  private func finishJoin(_ tile: TileModel, place: Double?, endsHere: Bool = false) {
    guard joining.remove(tile.id) != nil else { return }
    endJoin(tile.id)
    tile.isHeldByTogether = false
    if endsHere { return tile.endAtItsEnd() }
    guard place != nil else { return tile.handOver() }
    tile.markStarted()
    pendingCheck = true
    guard viewerWantsPlay else { return }
    if tile.isLent { return tile.player.play() }
    if let lead = leader(among: steady.filter { $0 !== tile }) {
      let host = lead.player.hostTime
      let plan = StepKeeper.plan(readings(of: [lead, tile]), leader: lead.id, isPlaying: true, hostTime: host, aligns: true)
      if let start = plan.starts.first(where: { $0.id == tile.id }) {
        tile.player.start(at: start.at, hostTime: plan.hostTime)
      }
      keeper.started(at: host)
    } else if holding == nil {
      let host = tile.player.hostTime
      tile.player.start(at: tile.player.position, hostTime: host + StepKeeper.headStart)
      keeper.started(at: host)
    }
  }

  func removed(_ id: String) {
    joining.remove(id)
    droppedJoins.remove(id)
    endJoin(id)
    if var current = run, current.pending.remove(id) != nil {
      current.placed[id] = nil
      run = current
      if current.pending.isEmpty { finish(current.serial) }
    }
    if holding == id { release(serial, handsOver: false) }
    if tiles.count < 2 { turnOff() }
  }
}
