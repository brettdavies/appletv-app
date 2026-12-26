import AdAstraCore
import SwiftUI

struct TogetherScreen: View {
  private static let headerID = "header"

  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var lastStill: String?
  @State private var lastMenu: String?
  @State private var atTop = true
  @State private var clock = 0
  @State private var words: NoticeWords
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel) {
    self.model = model
    _words = State(initialValue: NoticeWords(time: model.services.time))
  }

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  var body: some View {
    if let together = model.together {
      content(together)
    } else {
      Palette.nearBlack.ignoresSafeArea()
    }
  }

  private func content(_ together: TogetherModel) -> some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let isDimmed = TroubleRules.dimsStills(in: state)
    let page = services.togetherPage(together.choice, mode: together.mode, at: now, calendar: calendar)
    let plan = together.plan(on: page, in: state.catalog, isDimmed: isDimmed)
    let live = isDimmed ? [] : liveVideos(at: now)
    let still = isDimmed ? nil : stillToReturnTo(on: page)
    let listTarget = plan.canStart ? TogetherLayout.startID : plan.chosen.first.map { TogetherLayout.rowID($0.id) }
    let syncKey = plan.start.map(\.id) + [String(state.catalog?.generatedAt.timeIntervalSince1970 ?? 0)]
    return HStack(alignment: .top, spacing: 0) {
      pictures(together, page: page, isDimmed: isDimmed, still: still)
      TogetherList(
        plan: plan, removedLine: together.removedLine, apartLine: model.togetherApartLine, focus: $focused, defaultTarget: listTarget,
        top: TogetherLayout.listTop(for: textSize, hasNotice: !live.isEmpty),
        onRemove: { remove($0, plan: plan, together) }, onStart: { model.startTogether() }
      )
    }
    .overlay(alignment: .topTrailing) { liveNotice(live) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("togetherScreen")
    .onBack { back(page: page, isDimmed: isDimmed) }
    .onPlayPauseCommand { model.startTogether() }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .onChange(of: page.choice) { _, effective in
      if together.choice != effective { together.choice = effective }
    }
    .onChange(of: focused) { _, new in
      guard let new else { return }
      if new.hasPrefix(LaunchMenus.idPrefix) {
        lastMenu = new
      } else {
        lastMenu = nil
        if !TogetherLayout.isList(new) { lastStill = new }
      }
    }
    .onChange(of: syncKey, initial: true) { model.syncTogetherFiles() }
    .task {
      await Task.yield()
      let startsInList = together.hasStarted || (plan.canStart && !plan.chosen.isEmpty)
      focused = startsInList ? listTarget ?? still : still
      // Focus on a picture scrolls the large header away, once the focus has moved.
      try? await Task.sleep(for: .milliseconds(100))
      if !startsInList, lastStill == page.videos.first?.id { showHeader() }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty)
    .movesWithTime(services: services, clock: $clock)
  }

  private func pictures(_ together: TogetherModel, page: LaunchPage, isDimmed: Bool, still: String?) -> some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page)
    let chosen = together.choices.ids
    return ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        TogetherHeader(
          page: page, isDimmed: isDimmed,
          notice: TroubleRules.notice(for: services.catalog.state, filters: services.preferences.filters, now: now),
          focus: $focused, choose: { choose($0, together, now: now, calendar: calendar) },
          chooseKind: { choose(kind: $0, together) }, onNoticeButton: { await services.perform($0) }
        )
        .id(Self.headerID)
        AllVideosGrid(
          groups: MonthGroups.groups(from: page.videos, calendar: calendar, byYear: page.groupsByYear),
          isDimmed: isDimmed, now: now, calendar: calendar, places: nil, returnTarget: still,
          focus: $focused, onAppearing: { _ in }, onSelect: { press($0, together) },
          columnCount: TogetherLayout.columns(for: textSize),
          chosenPosition: { id in chosen.firstIndex(of: id).map { $0 + 1 } },
          fadesUnchosen: chosen.count >= TogetherChoices.limit,
          landing: landingNamer(kind: page.kind)
        )
        .id(page.kind)
      }
      .padding(.leading, StillRow.margin)
      .padding(.bottom, 60)
    }
    .frame(width: TogetherLayout.listX(for: textSize))
    .scrollPosition($position)
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: lastMenu, shown: menus, still: still), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
  }

  private func liveVideos(at now: Date) -> [Video] {
    services.catalog.state.catalog.map { OpeningRules.liveVideos(in: $0, now: now) } ?? []
  }

  private func stillToReturnTo(on page: LaunchPage) -> String? {
    lastStill.flatMap { id in page.videos.contains { $0.id == id } ? id : nil } ?? page.videos.first?.id
  }

  private func landingNamer(kind: LandingKind?) -> (Video) -> StillRowItem.Landing? {
    guard let kind else { return { _ in nil } }
    let launches = Dictionary(
      (services.catalog.state.catalog?.launches ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }
    )
    let usesTerms = services.preferences.spaceflightTerms
    return { video in
      guard let launch = video.launchID.flatMap({ launches[$0] }) else { return nil }
      let words = LaunchWords(usesTerms: usesTerms, landingSite: launch.landingSite)
      return LandingRules.title(in: launch, kind: kind).map { StillRowItem.Landing(title: $0, words: words) }
    }
  }

  private func choose(kind: LandingKind, _ together: TogetherModel) {
    _ = together.change(to: kind, in: services.catalog.state.catalog)
    lastStill = nil
    if let words = together.removedLine { Announcer.post(words) }
  }

  private func choose(_ choice: LaunchChoice, _ together: TogetherModel, now: Date, calendar: Calendar) {
    let next = services.togetherPage(choice, mode: together.mode, at: now, calendar: calendar)
    together.choice = next.choice
    lastStill = nil
    Announcer.post("\(next.countLabel).")
  }

  private func press(_ video: Video, _ together: TogetherModel) {
    let answer = together.press(video.id)
    Announcer.post(answer == .full ? TogetherWords.fullAnnouncement : countWords(together))
  }

  private func remove(_ video: Video, plan: TogetherPlan, _ together: TogetherModel) {
    let index = plan.chosen.firstIndex { $0.id == video.id } ?? 0
    together.press(video.id)
    Announcer.post(countWords(together))
    let target = TogetherModel.target(
      afterRemovingAt: index, remaining: together.choices.ids, hasPair: !plan.pair.isEmpty
    )
    Task {
      await Task.yield()
      switch target {
      case let .row(id): focused = TogetherLayout.rowID(id)
      case .start: focused = TogetherLayout.startID
      case .still: focused = lastStill
      }
    }
  }

  private func countWords(_ together: TogetherModel) -> String {
    TogetherWords.announcement(chosen: together.choices.ids.count)
  }

  private func back(page: LaunchPage, isDimmed: Bool) {
    let destination = AllVideosBack.destination(
      focused: focused, groups: MonthGroups.groups(from: page.videos, calendar: .autoupdatingCurrent, byYear: page.groupsByYear),
      columns: TogetherLayout.columns(for: textSize), hasYearMenu: page.showsYearMenu && !isDimmed
    )
    guard destination == .top else { return model.leaveTogetherPage() }
    showHeader()
    lastStill = nil
    focused = LaunchMenus.yearID
  }

  private func showHeader() {
    withTransaction(Transaction(animation: nil)) { position.scrollTo(id: Self.headerID, anchor: .top) }
  }

  @ViewBuilder private func liveNotice(_ live: [Video]) -> some View {
    if !live.isEmpty, words.isShowing || atTop {
      WatchLiveNotice(live: live, showsWords: words.isShowing, model: model)
        .padding(.top, 60)
        .padding(.trailing, StillRow.margin)
        .focusSection()
    }
  }
}
