import AdAstraCore
import Foundation
import Observation

@MainActor @Observable
final class CountdownModel {
  #if DEBUG
  static let restSeconds: Double = ProcessInfo.processInfo.environment["REST_AFTER"].flatMap(Double.init) ?? 20
  #else
  static let restSeconds: Double = 20
  #endif
  static let moveSeconds: Double = 30
  static let spotCount = 4
  static let wakeReason = "countdown"
  static let startOptions = WatchOptions(showsOffer: false, soundRise: 5)

  let launchID: String
  let notice: NoticeWords
  private(set) var now: Date
  private(set) var isResting = false
  private(set) var spot = 0
  private(set) var liveElsewhere: [Video] = []

  @ObservationIgnored private let model: AppModel
  @ObservationIgnored private let holdsTimers: @MainActor () -> Bool
  @ObservationIgnored private let announce: @MainActor (String) -> Void
  @ObservationIgnored private let wakeLock: WakeLock
  @ObservationIgnored private var announcements = CountdownAnnouncements()
  @ObservationIgnored private var tasks: [Task<Void, Never>] = []
  @ObservationIgnored private var restTimer: Task<Void, Never>?
  @ObservationIgnored private var mover: Task<Void, Never>?
  @ObservationIgnored private var holdsWake = false
  @ObservationIgnored private var isDone = false

  init(
    launchID: String, model: AppModel, holdsTimers: @escaping @MainActor () -> Bool,
    announce: @escaping @MainActor (String) -> Void = { Announcer.post($0) }, wakeLock: WakeLock = .shared
  ) {
    self.launchID = launchID
    self.model = model
    self.holdsTimers = holdsTimers
    self.announce = announce
    self.wakeLock = wakeLock
    now = model.services.time.now
    notice = NoticeWords(time: model.services.time, holdsTimers: holdsTimers)
  }

  private var services: AppServices { model.services }
  private var calendar: Calendar { .autoupdatingCurrent }
  private var catalog: Catalog? { services.catalog.state.catalog }
  private var entry: LaunchEntry? { catalog?.launches.first { $0.id == launchID } }

  private var launchWords: LaunchWords { services.launchWords(for: launchID) }

  var title: String { entry?.title ?? "" }

  /// What the launch is, in the plain words of its own broadcast.
  var plainLine: String? {
    let own = catalog?.videos.filter { $0.launchID == launchID && !$0.description.isEmpty } ?? []
    return own.max { $0.date < $1.date }?.description
  }

  var state: NextLaunch.State { model.nextLaunch.state(now: now, calendar: calendar) }

  var words: CountdownWords {
    CountdownWords.make(
      for: state, plannedLine: model.nextLaunch.plannedLine(now: now, calendar: calendar), now: now, calendar: calendar,
      words: launchWords
    )
  }

  var promises: [String] {
    let hasBroadcast = catalog?.videos.contains { $0.launchID == launchID } == true
    return CountdownWords.promises(startsAutomatically: model.nextLaunch.startsAutomatically(now: now), hasBroadcast: hasBroadcast)
  }

  var picture: Video? {
    let pictured = catalog?.videos.filter { $0.images.wideOrSmall != nil } ?? []
    if let own = pictured.filter({ $0.launchID == launchID }).max(by: { $0.date < $1.date }) { return own }
    guard let rocket = entry?.rocket else { return nil }
    let sameRocket = Set(catalog?.launches.filter { $0.rocket == rocket }.map(\.id) ?? [])
    return pictured.filter { $0.state == .ended && $0.launchID.map(sameRocket.contains) == true }.max { $0.date < $1.date }
  }

  func pictureLine(for picture: Video) -> String? {
    guard picture.launchID != launchID else { return nil }
    return "Pictured: \(picture.shortName), \(GalleryRules.caption(for: picture, now: now, calendar: calendar))"
  }

  func start() {
    guard tasks.isEmpty, !isDone else { return }
    let time = services.time
    let source = services.catalog
    tasks.append(
      Task { [weak self] in
        for await _ in Observations({ source.state }) { self?.judge() }
      }
    )
    tasks.append(
      Task { [weak self] in
        for await event in source.events() { self?.received(event) }
      }
    )
    tasks.append(
      Task { [weak self] in
        while !Task.isCancelled {
          do { try await time.sleep(for: 1) } catch { return }
          self?.tick()
        }
      }
    )
    restart()
  }

  func stop() {
    isDone = true
    for task in tasks { task.cancel() }
    tasks = []
    restTimer?.cancel()
    mover?.cancel()
    setWake(false)
  }

  func pressedWhileAwake() {
    guard !isResting else { return }
    restart()
  }

  func wakeFromRest() {
    guard isResting else { return }
    isResting = false
    mover?.cancel()
    restart()
  }

  func leave() {
    guard !isDone else { return }
    stop()
    model.show(.gallery(focus: .nextLaunch))
  }

  private func tick() {
    now = services.time.now
    judge()
  }

  private func judge() {
    guard !isDone, case .countdown(launchID) = model.screen, let catalog else { return }
    model.refreshNextLaunch()
    now = services.time.now
    refreshLive(in: catalog)
    setWake(model.nextLaunch.launchID == launchID && model.nextLaunch.startsAutomatically(now: now))
    if model.nextLaunch.launchID == launchID, let words = announcements.words(for: state, name: title, words: launchWords) {
      announce(words)
    }
    if let own = OpeningRules.liveVideos(in: catalog, now: now).first(where: { $0.launchID == launchID }) {
      return begin(own)
    }
    if model.nextLaunch.launchID != launchID { leave() }
  }

  private func received(_ event: CatalogEvent) {
    guard !isDone, case let .wentLive(videos) = event else { return }
    if let own = videos.first(where: { $0.launchID == launchID }) { return begin(own) }
    guard let newest = videos.first else { return }
    notice.show()
    announce("\(newest.shortName) is live.")
  }

  private func begin(_ video: Video) {
    guard !isDone, case .countdown(launchID) = model.screen else { return }
    stop()
    model.handle(.watch(video, Self.startOptions))
  }

  private func refreshLive(in catalog: Catalog) {
    let others = OpeningRules.liveVideos(in: catalog, now: now).filter { $0.launchID != launchID }
    if others != liveElsewhere { liveElsewhere = others }
    if others.isEmpty { notice.hide() }
  }

  private func setWake(_ wanted: Bool) {
    guard wanted != holdsWake else { return }
    holdsWake = wanted
    if wanted { wakeLock.add(Self.wakeReason) } else { wakeLock.remove(Self.wakeReason) }
    DebugLog.write("wake lock \(wanted ? "on" : "off"): \(Self.wakeReason)")
  }

  private func restart() {
    restTimer?.cancel()
    let time = services.time
    restTimer = Task { [weak self] in
      do { try await time.sleep(for: Self.restSeconds) } catch { return }
      self?.rest()
    }
  }

  private func rest() {
    guard !isDone, !isResting, !holdsTimers() else { return }
    isResting = true
    let time = services.time
    mover = Task { [weak self] in
      while !Task.isCancelled {
        do { try await time.sleep(for: Self.moveSeconds) } catch { return }
        self?.moveSpot()
      }
    }
  }

  private func moveSpot() {
    spot = (spot + 1) % Self.spotCount
  }
}
