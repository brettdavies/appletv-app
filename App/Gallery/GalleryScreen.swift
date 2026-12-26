import AdAstraCore
import SwiftUI

struct GalleryScreen: View {
  let model: AppModel
  let focus: GalleryFocus?

  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var focused: GalleryFocus?
  @State private var shownID: String?
  @State private var clock = 0
  private let assistive = AssistiveState.shared

  private var services: AppServices { model.services }

  private var now: Date {
    _ = clock
    return services.time.now
  }

  var body: some View {
    let now = now
    let calendar = Calendar.autoupdatingCurrent
    let state = services.catalog.state
    let isDimmed = TroubleRules.dimsStills(in: state)
    let row = services.galleryRow(at: now)
    let live = isDimmed ? [] : row.filter(\.isLive)
    let cards = GalleryCards.shown(
      hasStills: !row.isEmpty, isDimmed: isDimmed, offersTogether: services.offersTogether,
      offersLanding: services.offersLanding
    )
    let start = startTarget(in: row, cards: cards)
    let startID = start.flatMap(Self.videoID)
    let hero = row.first { $0.id == (shownID ?? startID) } ?? row.first
    let notice = TroubleRules.notice(for: state, filters: services.preferences.filters, now: now)
    let isEmptyLibrary = notice?.button == .tryAgain && !isDimmed
    let onCard = textSize.isAccessibilitySize && cards.contains { $0.focus == focused }
    ZStack(alignment: .topLeading) {
      GalleryBackdrop(video: hero)
        .grayscale(isDimmed ? 1 : 0)
        .colorMultiply(isDimmed ? Color(white: 0.45) : .white)
      Palette.nearBlack
        .opacity(onCard ? GalleryCardLayout.cardsShade : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
      GalleryCardPage(cards: cards, focus: $focused, start: start, onOpen: { model.handle($0.action) }, upper: {
        VStack(alignment: .leading, spacing: 0) {
          topLine(live: live, hero: hero, isDimmed: isDimmed)
          heroSlot(hero, notice: isEmptyLibrary ? nil : notice, isDimmed: isDimmed, now: now, calendar: calendar)
            .opacity(onCard ? 0 : 1)
            .padding(.top, GalleryCardLayout.gapBelowBand(textSize))
            .padding(.bottom, GalleryCardLayout.gapAboveRow(textSize))
          StillRow(
            items: row.map { video in
              StillRowItem(
                video: video, placeSeconds: services.savedPlaces.place(for: video.id), now: now, calendar: calendar
              )
            },
            focus: $focused,
            start: start,
            isDimmed: isDimmed,
            onSelect: { model.handle(.watch($0, WatchOptions())) }
          )
          .frame(minHeight: textSize.isAccessibilitySize ? nil : GalleryCardLayout.rowHeight, alignment: .top)
        }
      })
      if let notice, isEmptyLibrary {
        TroubleNoticeView(notice: notice, wantsFocus: true, isCentered: true, onButton: { await services.perform($0) })
          .padding(.horizontal, StillRow.margin)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .ignoresSafeArea()
    .animation(assistive.reduceMotion ? nil : .easeInOut(duration: 0.3), value: onCard)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("gallery")
    .onChange(of: focused) { _, new in
      if let id = Self.videoID(new) { shownID = id }
      if let new { model.placeOnPage = .gallery(focus: new) }
    }
    .onChange(of: isDimmed) { _, dimmed in
      if !dimmed { focused = Self.refocus(on: shownID, in: row, fallback: start) }
    }
    .announcesGoingLive(services: services)
    .movesWithTime(services: services, clock: $clock)
    .task { await focusRequestedButton() }
  }

  private func topLine(live: [Video], hero: Video?, isDimmed: Bool) -> some View {
    Group {
      if !isDimmed {
        GalleryTopLine(
          wanted: GalleryRules.topLine(live: live, nextLaunch: nextLaunch, hasVideos: hero != nil),
          focus: $focused,
          onNextLaunch: { model.handle(.countdown(launchID: $0)) },
          onWatchLive: { if let request = AppRequest.watchLive(live) { model.handle(request) } },
          onMultiview: { if let hero { model.handle(.multiview(.with(hero))) } },
          onSearch: { model.handle(.search) },
          onSettings: { model.handle(.settings) }
        )
      }
    }
    .frame(minHeight: GlassMetrics.buttonHeight, alignment: .top)
    .padding(.horizontal, StillRow.margin)
  }

  private var nextLaunch: TopLineContent.First? {
    guard let text = model.nextLaunchText, let id = model.nextLaunch.launchID else { return nil }
    let short = model.nextLaunch.buttonText(
      now: now, calendar: .autoupdatingCurrent, words: services.launchWords(for: id), isShort: true
    )
    return .nextLaunch(launchID: id, text: text, short: short ?? text)
  }

  private func heroSlot(
    _ hero: Video?, notice: TroubleNotice?, isDimmed: Bool, now: Date, calendar: Calendar
  ) -> some View {
    Group {
      if let notice {
        TroubleNoticeView(
          notice: notice, size: isDimmed ? .hero : .message, wantsFocus: notice.button == .tryAgain,
          onButton: { await services.perform($0) }
        )
      } else if let hero {
        GalleryHero(
          title: hero.title,
          facts: GalleryRules.facts(
            for: hero, placeSeconds: services.savedPlaces.place(for: hero.id), now: now, calendar: calendar
          ),
          isLive: hero.isLive,
          guestLine: hero.description.isEmpty ? nil : hero.description
        )
      } else {
        Color.clear
      }
    }
    .padding(.horizontal, StillRow.margin)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
  }

  private func startTarget(in row: [Video], cards: [GalleryCard]) -> GalleryFocus? {
    if case let .video(id)? = focus, row.contains(where: { $0.id == id }) { return focus }
    if let focus, cards.contains(where: { $0.focus == focus }) { return focus }
    return row.first.map { .video($0.id) }
  }

  static func refocus(on last: String?, in row: [Video], fallback: GalleryFocus?) -> GalleryFocus? {
    guard let last, row.contains(where: { $0.id == last }) else { return fallback }
    return .video(last)
  }

  private static func videoID(_ target: GalleryFocus?) -> String? {
    if case let .video(id)? = target { id } else { nil }
  }

  private func focusRequestedButton() async {
    let row = services.galleryRow(at: now)
    let hasLive = row.contains(where: \.isLive)
    let cards = GalleryCards.shown(
      hasStills: !row.isEmpty, isDimmed: TroubleRules.dimsStills(in: services.catalog.state),
      offersTogether: services.offersTogether, offersLanding: services.offersLanding
    )
    switch focus {
    case .nextLaunch where model.nextLaunchText != nil && !hasLive: await Task.yield(); focused = .nextLaunch
    case .settings: await Task.yield(); focused = .settings
    case .search: await Task.yield(); focused = .search
    case let target? where cards.contains(where: { $0.focus == target }): await Task.yield(); focused = target
    default: break
    }
  }
}
