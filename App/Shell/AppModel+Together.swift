import AdAstraCore
import Foundation

extension AppModel {
  /// The page's model lives while the page shows and while the pictures it started, or their full-screen player, do.
  func keepTogether(for next: Screen) {
    switch next {
    case .launchTogether:
      if together == nil { together = TogetherModel() }
    case .multiview, .player(_, origin: .multiview):
      if !splitCameFromTogetherPage, multiview?.openedFrom != .leftOpen { releaseTogether() }
    case .player(_, origin: .launchTogether), .player(_, origin: .leftOpen):
      break
    default:
      releaseTogether()
    }
  }

  func releaseTogether() {
    guard let open = together else { return }
    if open.playerReturn == nil { keptChoices[open.mode.landingKind != nil] = (open.mode, open.choices.ids) }
    open.release(store: services.launches)
    together = nil
  }

  var splitCameFromTogetherPage: Bool { multiview?.openedFrom == .launchTogether }

  func handleTogether(_ request: AppRequest) {
    switch request {
    case .launchTogether: showTogetherPage(.launch)
    case .landTogether: showTogetherPage(keptChoices[true]?.mode ?? .land(.booster))
    case let .launchTogetherWith(video): openTogetherPage(with: video)
    case let .landTogetherWith(video, kind): openTogetherPage(with: video, mode: .land(kind))
    default: break
    }
  }

  /// Opens the page of a mode with its last choices, less those that can't take part any more. A page that is open in
  /// the other mode is not this one, so it goes.
  func showTogetherPage(_ mode: TogetherMode) {
    if let open = together, (open.mode.landingKind == nil) != (mode.landingKind == nil) { releaseTogether() }
    if together == nil {
      var choices = TogetherChoices(keptChoices[mode.landingKind != nil]?.ids ?? [])
      if let catalog = services.catalog.state.catalog { choices.drop(missingFrom: catalog, mode: mode) }
      together = TogetherModel(mode: mode, choosing: choices.ids)
    }
    show(.launchTogether)
  }

  var togetherPlan: TogetherPlan? {
    guard let together else { return nil }
    let state = services.catalog.state
    let page = services.togetherPage(
      together.choice, mode: together.mode, at: services.time.now, calendar: .autoupdatingCurrent
    )
    return together.plan(on: page, in: state.catalog, isDimmed: TroubleRules.dimsStills(in: state))
  }

  var togetherApartLine: String? {
    guard togetherPlan?.mode.landingKind == nil else { return nil }
    let files = (togetherPlan?.start ?? []).map { $0.launchID.flatMap { services.launches.launchFile($0) } }
    return TogetherWords.mayBeApart(files: files) ? TogetherWords.apartLine : nil
  }

  func syncTogetherFiles() {
    guard let together, let plan = togetherPlan else { return }
    together.sync(plan, in: services.catalog.state.catalog, store: services.launches)
  }

  /// Opens the page with the video's launch chosen. Back leads to the video, at its place.
  func openTogetherPage(with video: Video, mode: TogetherMode = .launch) {
    guard case let .player(model, origin) = screen, origin != .multiview else { return showTogetherPage(mode) }
    if origin == .launchTogether {
      let id = listedID(of: video)
      if let open = together, (open.mode.landingKind == nil) != (mode.landingKind == nil) {
        releaseTogether()
        together = TogetherModel(mode: mode, choosing: [id], returningTo: open.playerReturn)
        return show(.launchTogether)
      }
      if let kind = mode.landingKind, together?.mode != mode {
        _ = together?.change(to: kind, in: services.catalog.state.catalog)
      }
      if together?.choices.ids.contains(id) == false { together?.press(id) }
      return show(.launchTogether)
    }
    together = TogetherModel(
      mode: mode, choosing: [listedID(of: video)], returningTo: playerReturn(of: model, to: origin)
    )
    show(.launchTogether)
  }

  /// The page lists the newest broadcast of each launch, so that one stands for the video's launch.
  private func listedID(of video: Video) -> String {
    let listed = services.catalog.state.catalog.map { TogetherLibrary.videos(in: $0) } ?? []
    return listed.first { $0.launchID == video.launchID }?.id ?? video.id
  }

  func leaveTogetherPage() {
    guard case .launchTogether = screen else { return }
    let card: GalleryFocus = together?.mode.landingKind == nil ? .launchTogether : .landTogether
    guard let back = together?.playerReturn else { return handle(.gallery(focus: card)) }
    returnToVideo(back)
  }

  /// Opens what Start plays: the chosen launches, or the ready-made pair. Nothing happens while Start is off.
  func startTogether() {
    guard let together, let plan = togetherPlan, plan.canStart else { return }
    together.hasStarted = true
    handle(.multiview(.together(plan.start, plan.mode)))
    multiview?.turnOnTogetherWhenReady(mode: plan.mode)
  }
}
