import AdAstraCore
import SwiftUI

struct LaunchMenus: View {
  static let idPrefix = "#"
  static let kindID = idPrefix + "kind"
  static let rocketID = idPrefix + "rocket"
  static let siteID = idPrefix + "site"
  static let yearID = idPrefix + "year"
  static let videosID = idPrefix + "videos"
  static let searchID = idPrefix + "search"

  let page: LaunchPage
  let focus: FocusState<String?>.Binding
  let choose: (LaunchChoice) -> Void
  var chooseKind: (LandingKind) -> Void = { _ in }
  var chooseVideos: (VideoFilters) -> Void = { _ in }
  var onSearch: (() -> Void)?
  var onRightOfSearch: () -> Void = {}
  @Environment(\.dynamicTypeSize) private var textSize

  static func shownIDs(on page: LaunchPage) -> [String] {
    (page.showsKindMenu ? [kindID] : []) + (page.rockets.isEmpty ? [] : [rocketID]) + (page.sites.isEmpty ? [] : [siteID]) + (page.showsYearMenu ? [yearID] : [])
      + (page.showsVideoKindsMenu ? [videosID] : [])
  }

  /// With no focus, the focus engine takes its default: the last menu that had focus while it is still on the page,
  /// otherwise `still`.
  static func defaultFocus(lastMenu: String?, shown: [String], still: String?) -> String? {
    lastMenu.flatMap { shown.contains($0) ? $0 : nil } ?? still
  }

  var body: some View {
    let shown = Self.shownIDs(on: page)
    WrappedRow(spacing: GlassMetrics.buttonSpacing) {
      if shown.contains(Self.kindID) { kindMenu }
      if shown.contains(Self.rocketID) { rocketMenu }
      if shown.contains(Self.siteID) { siteMenu }
      if shown.contains(Self.yearID) { yearMenu }
      if shown.contains(Self.videosID) { videosMenu }
      if let onSearch { searchButton(onSearch) }
    }
  }

  private func searchButton(_ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 14) {
        Image(systemName: "magnifyingglass")
        if !textSize.isAccessibilitySize { Text("Search") }
      }
    }
    .buttonStyle(.capsuleGlass)
    .focused(focus, equals: Self.searchID)
    .onMoveCommand { if $0 == .right { onRightOfSearch() } }
    .accessibilityLabel("Search")
    .accessibilityIdentifier("allVideosSearch")
  }

  private var kindMenu: some View {
    let kind = page.kind ?? .booster
    return ChoiceMenu(
      name: "Kind of landing", id: "kind", title: TogetherWords.kindTitle(kind), isChosen: kind != page.restKind,
      focus: focus, selection: Binding(get: { kind }, set: { chooseKind($0) })
    ) {
      ForEach(page.kinds, id: \.self) { Text(TogetherWords.kindTitle($0)).tag($0) }
    }
  }

  private var rocketMenu: some View {
    let rocket = page.choice.rocket
    return ChoiceMenu(
      name: "Rocket", id: "rocket", title: rocket?.words ?? "All Rockets", isChosen: rocket != nil, focus: focus,
      selection: binding(rocket) { $0.rocket = $1 }
    ) {
      Text("All Rockets").tag(Rocket?.none)
      ForEach(page.rockets, id: \.self) { Text($0.words).tag(Rocket?.some($0)) }
    }
  }

  private var siteMenu: some View {
    let site = page.choice.site
    return ChoiceMenu(
      name: "Landing site", id: "site", title: site?.words ?? "All Landing Sites", isChosen: site != nil, focus: focus,
      selection: binding(site) { $0.site = $1 }
    ) {
      Text("All Landing Sites").tag(LandingSite?.none)
      ForEach(page.sites, id: \.self) { Text($0.words).tag(LandingSite?.some($0)) }
    }
  }

  private var yearMenu: some View {
    let options: [YearOption] = (page.offersRecent ? [.recent] : []) + [.allYears] + page.years.map { .year($0) }
    return ChoiceMenu(
      name: "Year", id: "year", title: page.window.words, isChosen: page.window != page.restWindow, focus: focus,
      selection: binding(page.window) { $0.year = $1 }
    ) {
      ForEach(options, id: \.self) { Text($0.words).tag($0) }
    }
  }

  private var videosMenu: some View {
    let kinds = page.videoKinds ?? .firstChoice
    return ChoiceMenu(
      name: "Kind of video", id: "videos", title: kinds.title, isChosen: kinds != .firstChoice, focus: focus,
      selection: Binding(get: { kinds }, set: { chooseVideos($0) })
    ) {
      ForEach(VideoFilters.choices, id: \.self) { Text($0.title).tag($0) }
    }
  }

  private func binding<Value>(_ current: Value, set apply: @escaping (inout LaunchChoice, Value) -> Void) -> Binding<Value> {
    Binding(
      get: { current },
      set: { value in
        var next = page.choice
        apply(&next, value)
        choose(next)
      }
    )
  }
}

private struct ChoiceMenu<Value: Hashable, Choices: View>: View {
  let name: String
  let id: String
  let title: String
  let isChosen: Bool
  let focus: FocusState<String?>.Binding
  @Binding var selection: Value
  @ViewBuilder let choices: Choices

  init(
    name: String, id: String, title: String, isChosen: Bool, focus: FocusState<String?>.Binding,
    selection: Binding<Value>, @ViewBuilder choices: () -> Choices
  ) {
    self.name = name
    self.id = id
    self.title = title
    self.isChosen = isChosen
    self.focus = focus
    _selection = selection
    self.choices = choices()
  }

  var body: some View {
    Menu {
      Picker(name, selection: $selection) { choices }
        .pickerStyle(.inline)
    } label: {
      HStack(spacing: 14) {
        if isChosen { Image(systemName: "checkmark.circle.fill") }
        Text(title)
        Image(systemName: "chevron.down").imageScale(.small)
      }
    }
    .buttonStyle(.capsuleGlass)
    .focused(focus, equals: LaunchMenus.idPrefix + id)
    .accessibilityLabel(name)
    .accessibilityValue(title)
    .accessibilityIdentifier("menu-\(id)")
  }
}

private struct WrappedRow: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
    arrange(subviews, within: proposal.width ?? .infinity).size
  }

  func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
    let origins = arrange(subviews, within: bounds.width).origins
    for (subview, origin) in zip(subviews, origins) {
      subview.place(at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y), proposal: .unspecified)
    }
  }

  private func arrange(_ subviews: Subviews, within width: CGFloat) -> (size: CGSize, origins: [CGPoint]) {
    var origins: [CGPoint] = []
    var x: CGFloat = 0
    var y: CGFloat = 0
    var rowHeight: CGFloat = 0
    var widest: CGFloat = 0
    for subview in subviews {
      let size = subview.sizeThatFits(.unspecified)
      if x > 0, x + size.width > width {
        x = 0
        y += rowHeight + spacing
        rowHeight = 0
      }
      origins.append(CGPoint(x: x, y: y))
      x += size.width
      widest = max(widest, x)
      x += spacing
      rowHeight = max(rowHeight, size.height)
    }
    return (CGSize(width: widest, height: y + rowHeight), origins)
  }
}
