import AdAstraCore
import SwiftUI

struct AllVideosScreen: View {
  private static let headerID = "header"
  private static let noticeID = LaunchMenus.idPrefix + "live"

  let model: AppModel

  @FocusState private var focused: String?
  @State private var position = ScrollPosition()
  @State private var pendingFocus: String?
  @State private var returnTarget: String?
  @State private var heldStill: String?
  @State private var wholeStills: [String] = []
  @State private var lastStill: String?
  @State private var lastMenu: String?
  @State private var atTop = true
  @State private var clock = 0
  @State private var words: NoticeWords
  @Environment(\.dynamicTypeSize) private var textSize

  init(model: AppModel, focus: String?) {
    self.model = model
    let services = model.services
    let page = services.launchPage(model.launchChoice, at: services.time.now, calendar: .autoupdatingCurrent)
    let held = focus.flatMap { id in page.videos.contains { $0.id == id } ? id : nil }
    _pendingFocus = State(initialValue: held ?? (focus == LaunchMenus.searchID ? nil : page.videos.first?.id))
    _returnTarget = State(initialValue: held)
    _lastStill = State(initialValue: held)
    _lastMenu = State(initialValue: focus == LaunchMenus.searchID ? focus : nil)
    _words = State(initialValue: NoticeWords(time: model.services.time))
  }

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  var body: some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let filters = services.preferences.filters
    let page = services.launchPage(model.launchChoice, at: now, calendar: calendar)
    let list = page.videos
    let isDimmed = TroubleRules.dimsStills(in: state)
    let live = isDimmed ? [] : list.filter(\.isLive)
    let groups = MonthGroups.groups(from: list, calendar: calendar, byYear: page.groupsByYear)
    let target = isDimmed ? nil : stillToReturnTo(in: list)
    let menus = isDimmed ? [] : LaunchMenus.shownIDs(on: page) + [LaunchMenus.searchID]
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        AllVideosHeader(
          page: page, isDimmed: isDimmed, notice: TroubleRules.notice(for: state, filters: filters, now: now),
          focus: $focused, choose: { choose($0, now: now, calendar: calendar) },
          chooseVideos: { choose(videos: $0, from: page.choice, now: now, calendar: calendar) },
          onNoticeButton: { await services.perform($0) }, onSearch: { model.handle(.search) },
          onRightOfSearch: { if showsNotice(live) { focused = Self.noticeID } }
        )
        .id(Self.headerID)
        AllVideosGrid(
          groups: groups, isDimmed: isDimmed, now: now, calendar: calendar, places: services.savedPlaces,
          returnTarget: target, focus: $focused, onAppearing: focusIfReturning, onSelect: { play($0) }
        )
      }
      .padding(.horizontal, StillRow.margin)
      .padding(.bottom, 60)
    }
    .scrollPosition($position)
    .onScrollTargetVisibilityChange(idType: String.self, threshold: 1) { wholeStills = $0 }
    .defaultFocus(
      $focused, LaunchMenus.defaultFocus(lastMenu: lastMenu, shown: menus, still: target), priority: .userInitiated
    )
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 1 } action: { _, new in
      atTop = new
    }
    .overlay(alignment: .topTrailing) { liveNotice(live) }
    .background(Palette.nearBlack.ignoresSafeArea())
    .ignoresSafeArea()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("allVideosScreen")
    .onBack { back(groups: groups, hasYearMenu: page.showsYearMenu && !isDimmed) }
    .onPlayPauseCommand { if let id = focused, let video = list.first(where: { $0.id == id }) { play(video) } }
    .task(id: returnTarget.flatMap { id in list.contains { $0.id == id } ? id : nil }) {
      guard let id = returnTarget, list.contains(where: { $0.id == id }) else { return }
      position.scrollTo(id: id, anchor: .center)
      returnTarget = nil
    }
    .onChange(of: groups.map { $0.videos.map(\.id) }) { old, new in
      keepStillInFocus(from: old.flatMap(\.self), to: new.flatMap(\.self))
    }
    .task(id: heldStill) {
      guard let id = heldStill else { return }
      // The visibility report follows the layout of the changed list.
      try? await Task.sleep(for: .milliseconds(100))
      guard heldStill == id else { return }
      if !wholeStills.contains(id) { position.scrollTo(id: id, anchor: .center) }
      focused = id
      heldStill = nil
    }
    .onChange(of: isDimmed) { _, dimmed in
      if dimmed { position.scrollTo(edge: .top) }
    }
    .onChange(of: page.choice) { _, effective in
      if model.launchChoice != effective { model.launchChoice = effective }
    }
    .onChange(of: focused) { _, new in
      guard let new else { return }
      if new.hasPrefix(LaunchMenus.idPrefix) {
        lastMenu = new
      } else {
        lastStill = new
        lastMenu = nil
        model.placeOnPage = .allVideos(focus: new)
      }
    }
    .feedsLiveNotice(words, services: services, hasLive: !live.isEmpty)
    .movesWithTime(services: services, clock: $clock)
  }

  private func stillToReturnTo(in list: [Video]) -> String? {
    lastStill.flatMap { id in list.contains { $0.id == id } ? id : nil } ?? list.first?.id
  }

  private func keepStillInFocus(from old: [String], to new: [String]) {
    guard let held = focused, let index = old.firstIndex(of: held), !new.isEmpty else { return }
    heldStill = new.contains(held) ? held : new[min(index, new.count - 1)]
  }

  private func choose(_ choice: LaunchChoice, now: Date, calendar: Calendar) {
    let next = services.launchPage(choice, at: now, calendar: calendar)
    model.launchChoice = next.choice
    lastStill = nil
    Announcer.post(next.countLine)
  }

  private func choose(videos kinds: VideoFilters, from choice: LaunchChoice, now: Date, calendar: Calendar) {
    services.preferences.filters = kinds
    choose(choice.showing(kinds), now: now, calendar: calendar)
  }

  private func back(groups: [MonthGroup], hasYearMenu: Bool) {
    let destination = AllVideosBack.destination(
      focused: focused, groups: groups, columns: AllVideosGrid.columnCount(for: textSize), hasYearMenu: hasYearMenu
    )
    guard destination == .top else { return model.handle(.gallery(focus: .allVideos)) }
    // The lazy grid only estimates the height of what it has not drawn, so a jump to the top edge can stop above it.
    withTransaction(Transaction(animation: nil)) { position.scrollTo(id: Self.headerID, anchor: .top) }
    lastStill = nil
    focused = LaunchMenus.yearID
  }

  private func showsNotice(_ live: [Video]) -> Bool { !live.isEmpty && (words.isShowing || atTop) }

  /// As wide as the page, so that Up from any menu reaches it.
  @ViewBuilder private func liveNotice(_ live: [Video]) -> some View {
    if showsNotice(live) {
      WatchLiveNotice(live: live, showsWords: words.isShowing, model: model)
        .focused($focused, equals: Self.noticeID)
        .padding(.top, 60)
        .padding(.trailing, StillRow.margin)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .focusSection()
    }
  }

  private func focusIfReturning(_ id: String) {
    guard pendingFocus == id else { return }
    pendingFocus = nil
    focused = id
  }

  private func play(_ video: Video) {
    model.handle(.watch(video, WatchOptions()))
  }
}
