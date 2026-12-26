import AdAstraCore
import Observation
import SwiftUI

enum OpeningPhase {
  case starting, late, settled
}

extension AppModel {
  static let lateAnswerSeconds: Double = 10

  func start() {
    guard !isStarted else { return }
    isStarted = true
    openedAt = ContinuousClock.now
    DebugLog.write("app opened")
    let catalog = services.catalog
    watchers.append(
      Task { [weak self] in
        for await state in Observations({ catalog.state }) {
          self?.refreshNextLaunch()
          self?.evaluate(state)
          self?.updateShelf(for: state)
        }
      }
    )
    let time = services.time
    watchers.append(
      Task { [weak self] in
        do { try await time.sleep(for: Self.lateAnswerSeconds) } catch { return }
        self?.lateWindowEnded()
      }
    )
    catalog.start()
  }

  func pressed() {
    noteViewerActed()
  }

  func noteViewerActed() {
    viewerActed = true
    if returning != nil { actedWhileReturning = true }
  }

  func handle(url: URL) {
    guard let link = DeepLink(url: url) else { return }
    pendingLink = link
    evaluate(services.catalog.state)
  }

  func scenePhaseChanged(_ scenePhase: ScenePhase) {
    switch scenePhase {
    case .background:
      wasInBackground = true
      returning?.cancel()
      returning = nil
      multiview?.scenePhaseChanged(scenePhase)
      forwardWhileUnmounted(scenePhase)
    case .active where wasInBackground:
      wasInBackground = false
      forwardWhileUnmounted(scenePhase)
      actedWhileReturning = false
      let catalog = services.catalog
      returning = Task { [weak self] in
        await catalog.refresh()
        guard !Task.isCancelled else { return }
        self?.finishReturning()
      }
    default:
      break
    }
  }

  var isReturning: Bool { wasInBackground || returning != nil }

  private func forwardWhileUnmounted(_ scenePhase: ScenePhase) {
    guard openingStill != nil, case let .player(model, _) = screen else { return }
    model.scenePhaseChanged(scenePhase)
  }

  private func lateWindowEnded() {
    lateWindowIsOpen = false
    if phase == .late { phase = .settled }
    if pendingLink != nil { evaluate(services.catalog.state) }
  }

  func evaluate(_ state: CatalogState) {
    switch (phase, state) {
    case (_, .waiting):
      break
    case let (.starting, .ready(catalog, freshness)):
      phase = freshness == .fresh ? .settled : .late
      decide(catalog, waitsForFresh: freshness == .saved, reopens: false)
    case let (.starting, .noConnection(saved)):
      phase = .late
      openOffline(with: saved)
    case (.starting, .unavailable):
      showTrouble()
    case (_, .noConnection), (_, .unavailable):
      stopWaiting(for: state)
    case let (.late, .ready(catalog, .fresh)):
      let reopens = !viewerActed
      phase = .settled
      if isReturning, pendingLink != nil { break }
      decide(catalog, waitsForFresh: false, reopens: reopens)
    case let (_, .ready(catalog, freshness)):
      guard pendingLink != nil || screen.isTrouble, !isReturning else { break }
      decide(catalog, waitsForFresh: freshness == .saved && phase != .settled, reopens: false)
    }
  }

  private func stopWaiting(for state: CatalogState) {
    guard case .opening = screen else {
      if !(screen.isTrouble && lateWindowIsOpen) { pendingLink = nil }
      return
    }
    if case let .noConnection(saved) = state { openOffline(with: saved) } else { showTrouble() }
  }

  private func showTrouble() {
    phase = lateWindowIsOpen ? .late : .settled
    if !lateWindowIsOpen { pendingLink = nil }
    setScreen(.trouble)
  }

  private func openOffline(with saved: Catalog?) {
    guard let saved else { return showTrouble() }
    let link = pendingLink
    pendingLink = nil
    if let link, let landing = landing(for: link, in: saved, now: services.time.now) {
      perform(landing)
    } else {
      show(.gallery(focus: nil))
    }
  }

  func decide(_ catalog: Catalog, waitsForFresh: Bool = false, reopens: Bool = false) {
    let now = services.time.now
    if let link = pendingLink {
      if let landing = landing(for: link, in: catalog, now: now) {
        pendingLink = nil
        perform(landing)
        return
      }
      if waitsForFresh { return }
      pendingLink = nil
      switch screen {
      case .opening, .trouble: perform(.rules(openingRules(in: catalog, now: now)))
      default: break
      }
      return report(link)
    }
    switch screen {
    case .opening: break
    case .trouble where reopens: break
    case .trouble: return show(.gallery(focus: nil))
    case .gallery where reopens: break
    default: return
    }
    perform(.rules(openingRules(in: catalog, now: now)))
  }

  /// Takes a link that leads nowhere out of the way of what a return to the app does.
  func deadLink(in state: CatalogState) -> DeepLink? {
    guard let link = pendingLink, let catalog = state.catalog,
          landing(for: link, in: catalog, now: services.time.now) == nil
    else { return nil }
    pendingLink = nil
    return link
  }

  /// Only a fresh list can say that something is gone.
  func report(_ link: DeepLink) {
    if case .ready(_, .fresh) = services.catalog.state { alert = .linkIsGone(link) }
  }

  func openingRules(in catalog: Catalog, now: Date) -> Opening {
    OpeningRules.opening(in: catalog, now: now)
  }
}
