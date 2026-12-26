import Foundation

public struct NextLaunch: Sendable, Equatable {
  public static let manifestLifetime: Double = 10800
  public static let daysFrom: Double = 86400
  public static let startsUntilAfter: Double = 3600
  private static let yieldsAfter: Double = 86400

  public enum State: Sendable, Equatable {
    case none
    case dateOnly(Date)
    case days(Int, planned: Date)
    case ticking(remaining: Double, planned: Date)
    case comingUp(planned: Date)
    case hold
    case calledOff
    case clockOld(planned: Date)
    case passed
  }

  private struct Plan: Sendable, Equatable {
    let time: Date
    let precision: PlannedPrecision?
  }

  /// The last thing the launch's own file said. It outlives the file, which is let go when nothing needs it.
  private struct Heard: Sendable, Equatable {
    let file: LaunchFile
    let plan: Plan?
    let listed: Plan?
  }

  public private(set) var launchID: String?
  public private(set) var movedFrom: Date?
  private var plan: Plan?
  private var file: LaunchFile?
  private var heard: Heard?
  private var isOnHold = false
  private var knownTimes: Set<Date> = []
  private var calledOffTimes: Set<Date>?
  private var manifestGeneratedAt: Date?
  private var dismissed = DismissedLaunches()

  public init() {}

  public mutating func update(catalog: Catalog, file offered: LaunchFile?, now: Date, calendar: Calendar) {
    let launchFile = offered.map { StampFreshness.isFresh($0.generatedAt, within: .infinity, now: now) } == false ? file : offered
    manifestGeneratedAt = catalog.generatedAt
    dismissed.prune(keeping: Set(catalog.launches.map(\.id)), now: now)
    if let id = launchID { keepOrDismiss(id, catalog: catalog, file: launchFile, now: now) }
    if let other = otherItemFile(launchFile, now: now) { dismissed.reopen(for: other) }
    yieldToSooner(catalog: catalog, file: launchFile, now: now, calendar: calendar)
    if launchID == nil { choose(from: catalog, now: now, calendar: calendar) }
    if let other = otherItemFile(launchFile, now: now) {
      dismissed.absorb(other, planned: catalog.launches.first { $0.id == other.id }?.plannedLiftoffAt)
    }
    guard let id = launchID, let entry = catalog.launches.first(where: { $0.id == id }) else { return }
    let held = file
    file = accepted(launchFile, for: id, now: now)
    noteTimes(entry, held: held)
    follow(entry, now: now)
    let isSilent = plan == nil && entry.plannedLiftoffAt == nil && !isOnHold && file?.status != .scrubbed
    if isSilent, soonest(in: catalog, now: now, calendar: calendar) != nil {
      clear()
      update(catalog: catalog, file: offered, now: now, calendar: calendar)
    }
  }

  public func state(now: Date, calendar: Calendar) -> State {
    guard launchID != nil else { return .none }
    switch file?.status {
    case .liftedOff: return .none
    case .scrubbed: return file?.showsCalledOff(now: now) == true ? .calledOff : .none
    case .holding where file?.clockIsFresh(now: now) == true: return .hold
    default: break
    }
    guard let planned = plan?.time else { return .none }
    let remaining = planned.timeIntervalSince(now)
    if plan?.precision == .day {
      return remaining >= 0 || calendar.isDate(now, inSameDayAs: planned) ? .dateOnly(planned) : .passed
    }
    guard remaining >= 0 else { return .passed }
    if let days = wholeDays(from: now, to: planned, calendar: calendar) { return .days(days, planned: planned) }
    guard isClockTrusted(now: now, remaining: remaining) else { return .clockOld(planned: planned) }
    return remaining > LaunchFile.comingUpSeconds
      ? .ticking(remaining: remaining, planned: planned) : .comingUp(planned: planned)
  }

  public func startsAutomatically(now: Date) -> Bool {
    guard launchID != nil, plan?.precision == .minute, let planned = plan?.time else { return false }
    if file?.isEnding == true { return false }
    return now.timeIntervalSince(planned) <= Self.startsUntilAfter
  }

  /// `isShort` leaves out "Next Launch", for a button without the room, so that the time itself is never cut.
  public func buttonText(
    now: Date, calendar: Calendar, words: LaunchWords = LaunchWords(), isShort: Bool = false
  ) -> String? {
    switch state(now: now, calendar: calendar) {
    case .hold: return isShort ? "Launch on hold" : "Next Launch, on hold"
    case .calledOff where isShort: return words.scrubbed
    case .calledOff: return words.usesTerms ? "Next Launch, scrubbed" : "Next Launch, called off"
    default: break
    }
    guard launchID != nil, let planned = plan?.time else { return nil }
    let when =
      plan?.precision == .day
        ? LaunchDateText.day(planned, calendar: calendar) : LaunchDateText.button(planned, now: now, calendar: calendar)
    return isShort ? when.prefix(1).uppercased() + when.dropFirst() : "Next Launch, \(when)"
  }

  public func plannedLine(now: Date, calendar: Calendar) -> String? {
    guard launchID != nil, plan?.precision == .minute, let planned = plan?.time else { return nil }
    var line = "Planned for \(LaunchDateText.planned(planned, now: now, calendar: calendar))"
    if let movedFrom {
      let was =
        calendar.isDate(movedFrom, inSameDayAs: planned)
          ? LaunchDateText.time(movedFrom, calendar: calendar)
          : LaunchDateText.planned(movedFrom, now: now, calendar: calendar)
      line += ", moved from \(was)"
    }
    return line
  }

  private mutating func keepOrDismiss(_ id: String, catalog: Catalog, file incoming: LaunchFile?, now: Date) {
    let entry = catalog.launches.first { $0.id == id }
    let current = accepted(incoming, for: id, now: now)
    let liftedOff = current?.status == .liftedOff
    let calledOff = current?.status == .scrubbed
    let expired = calledOff && current?.showsCalledOff(now: now) == false
    if let current, liftedOff || expired || (calledOff && entry == nil) {
      let times = (calledOff ? calledOffTimes ?? knownTimes : knownTimes).union([current.plannedLiftoffAt].compactMap(\.self))
      dismissed.record(id, times: times, endedAt: current.generatedAt)
    }
    guard entry == nil || liftedOff || expired else { return }
    clear()
  }

  private mutating func clear() {
    (launchID, plan, movedFrom, file) = (nil, nil, nil, nil)
    (heard, isOnHold, knownTimes, calledOffTimes) = (nil, false, [], nil)
  }

  private mutating func yieldToSooner(catalog: Catalog, file incoming: LaunchFile?, now: Date, calendar: Calendar) {
    guard let id = launchID, let planned = plan, isFarAhead(planned, now: now, calendar: calendar),
          let key = catalog.launches.first(where: { $0.id == id })?.plannedLiftoffAt,
          let sooner = soonest(in: catalog, now: now, calendar: calendar), sooner.id != id,
          let time = sooner.plannedLiftoffAt, time < key
    else { return }
    let current = accepted(incoming, for: id, now: now)
    let isOnHold = current?.status == .holding && current?.clockIsFresh(now: now) == true
    if !isOnHold, current?.status != .scrubbed { clear() }
  }

  private func isFarAhead(_ planned: Plan, now: Date, calendar: Calendar) -> Bool {
    let start = planned.precision == .day ? calendar.startOfDay(for: planned.time) : planned.time
    return start.timeIntervalSince(now) > Self.yieldsAfter
  }

  private mutating func choose(from catalog: Catalog, now: Date, calendar: Calendar) {
    launchID = soonest(in: catalog, now: now, calendar: calendar)?.id
  }

  private func soonest(in catalog: Catalog, now: Date, calendar: Calendar) -> LaunchEntry? {
    catalog.launches.filter { entry in
      guard let time = entry.plannedLiftoffAt else { return false }
      let isAhead = time > now || (entry.plannedPrecision == .day && calendar.isDate(now, inSameDayAs: time))
      return isAhead && !dismissed.blocks(entry.id, at: time)
    }.min { ($0.plannedLiftoffAt ?? .distantFuture) < ($1.plannedLiftoffAt ?? .distantFuture) }
  }

  private func accepted(_ incoming: LaunchFile?, for id: String, now: Date) -> LaunchFile? {
    let held = file?.id == id ? file : nil
    let calledOff = held?.status == .scrubbed ? held : nil
    guard let incoming else { return calledOff }
    guard incoming.id == id else { return held }
    if let endedAt = dismissed.endedAt(id), incoming.generatedAt <= endedAt { return calledOff }
    if incoming.isEnding, isOutdated(incoming, now: now) { return calledOff }
    if let calledOff, !incoming.isEnding, incoming.generatedAt <= calledOff.generatedAt { return calledOff }
    return incoming
  }

  private func isOutdated(_ ending: LaunchFile, now: Date) -> Bool {
    guard DismissedLaunches.isForgotten(ending.generatedAt, now: now) else { return false }
    guard ending.id == launchID, let planned = plan?.time else { return true }
    return DismissedLaunches.isForgotten(ending.generatedAt, now: planned)
  }

  private func otherItemFile(_ incoming: LaunchFile?, now: Date) -> LaunchFile? {
    guard let incoming, incoming.id != launchID, accepted(incoming, for: incoming.id, now: now) == incoming else { return nil }
    return incoming
  }

  private mutating func noteTimes(_ entry: LaunchEntry, held: LaunchFile?) {
    let current = Set([entry.plannedLiftoffAt, file?.plannedLiftoffAt].compactMap(\.self))
    if file?.status == .scrubbed {
      calledOffTimes = calledOffTimes ?? (knownTimes.isEmpty ? current : knownTimes)
    } else {
      if held?.status == .scrubbed { knownTimes = [] }
      calledOffTimes = nil
    }
    knownTimes.formUnion(current)
  }

  /// The clock runs only toward the newest known time, and not while the newest word is a hold.
  private mutating func follow(_ entry: LaunchEntry, now: Date) {
    let listed = entry.plannedLiftoffAt.map { Plan(time: $0, precision: entry.plannedPrecision) }
    if let file, !file.isEnding, file != heard?.file, file.generatedAt >= heard?.file.generatedAt ?? .distantPast {
      heard = Heard(file: file, plan: plan(from: file, listed: listed), listed: listed)
    }
    let word = heard.flatMap { outranksTheList($0, listed: listed, now: now) ? $0 : nil }
    isOnHold = word?.file.status == .holding
    let next = word.map(\.plan) ?? listed
    // The list drops a launch's time once it has flown, which takes nothing back while its broadcast may still start.
    if next == nil, let plan, (0 ... Self.startsUntilAfter).contains(now.timeIntervalSince(plan.time)) { return }
    if let old = plan, let next, old.precision == .minute, next.precision == .minute, !Self.sameMinute(old.time, next.time) {
      movedFrom = old.time
    }
    plan = next
  }

  private func plan(from file: LaunchFile, listed: Plan?) -> Plan? {
    if let time = file.plannedLiftoffAt { return Plan(time: time, precision: file.plannedPrecision) }
    if file.status == .holding { return plan ?? listed }
    return listed?.precision == .day ? listed : nil
  }

  private func outranksTheList(_ heard: Heard, listed: Plan?, now: Date) -> Bool {
    let file = heard.file
    guard let listedAt = manifestGeneratedAt, StampFreshness.isFresh(listedAt, within: .infinity, now: now),
          listedAt > file.generatedAt
    else { return true }
    // The list says nothing of holds, so only a new time in it ends one.
    if file.status == .holding { return listed == heard.listed || listed == heard.plan }
    guard let time = file.plannedLiftoffAt, time.timeIntervalSince(now) <= LaunchFile.countdownWindow else { return false }
    return isFresh(file, now: now)
  }

  private func isFresh(_ file: LaunchFile, now: Date) -> Bool {
    file.isUpdated(within: LaunchFile.freshSeconds, now: now) && file.clockIsFresh(now: now)
  }

  private func isClockTrusted(now: Date, remaining: Double) -> Bool {
    if isOnHold { return false }
    guard remaining <= LaunchFile.countdownWindow else {
      return manifestGeneratedAt.map { StampFreshness.isFresh($0, within: Self.manifestLifetime, now: now) } ?? false
    }
    return file.map { isFresh($0, now: now) } ?? false
  }

  private static func sameMinute(_ lhs: Date, _ rhs: Date) -> Bool {
    (lhs.timeIntervalSince1970 / 60).rounded(.down) == (rhs.timeIntervalSince1970 / 60).rounded(.down)
  }

  private func wholeDays(from now: Date, to planned: Date, calendar: Calendar) -> Int? {
    guard planned.timeIntervalSince(now) >= Self.daysFrom, !isOnHold else { return nil }
    let start = calendar.startOfDay(for: now)
    let days = calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: planned)).day
    return days.flatMap { $0 >= 1 ? $0 : nil }
  }
}
