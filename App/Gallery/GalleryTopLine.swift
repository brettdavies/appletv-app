import AdAstraCore
import SwiftUI

struct GalleryTopLine: View {
  static let firstWidth: CGFloat = 620
  static let largestTextFirstWidth: CGFloat = 760

  let wanted: TopLineContent
  let focus: FocusState<GalleryFocus?>.Binding
  let onNextLaunch: (String) -> Void
  let onWatchLive: () -> Void
  let onMultiview: () -> Void
  let onSearch: () -> Void
  let onSettings: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var kept: TopLineContent?
  /// The first button's width when focus came to the line, held until focus leaves so that no button moves.
  @State private var firstWidth: CGFloat?

  private var focused: TopLineContent.Button? {
    switch focus.wrappedValue {
    case .nextLaunch?: .first
    case .multiview?: .multiview
    case .search?: .search
    case .settings?: .settings
    default: nil
    }
  }

  var body: some View {
    let shown = TopLineContent.next(current: kept ?? wanted, wanted: wanted, focused: focused)
    HStack(spacing: GlassMetrics.buttonSpacing) {
      if let first = shown.first {
        firstButton(first)
      } else if focused != nil, let firstWidth {
        Color.clear.frame(width: firstWidth, height: 1)
      }
      if shown.hasMultiview { multiview }
      Spacer(minLength: GlassMetrics.buttonSpacing)
      if shown.hasSearch { search }
      settings
    }
    .focusSection()
    .onChange(of: shown, initial: true) { _, new in kept = new }
    .onChange(of: focused == nil && shown.first == nil) { _, isGone in
      if isGone { firstWidth = nil }
    }
    .onChange(of: focused == .first && wanted.first == nil) { _, isOver in
      if isOver { focus.wrappedValue = shown.hasMultiview ? .multiview : .settings }
    }
  }

  private func firstButton(_ first: TopLineContent.First) -> some View {
    let widest = textSize.isAccessibilitySize ? Self.largestTextFirstWidth : Self.firstWidth
    let held = focused == nil ? nil : firstWidth.map(GlassMetrics.contentWidth)
    return Button {
      switch first {
      case let .nextLaunch(launchID, _, _): onNextLaunch(launchID)
      case .watchLive: onWatchLive()
      }
    } label: {
      HStack(spacing: 14) {
        switch first {
        case let .nextLaunch(_, text, short):
          Image(systemName: "clock")
          nextLaunchWords(text, short: short)
        case let .watchLive(name): watchLiveWords(name)
        }
      }
      .frame(maxWidth: GlassMetrics.contentWidth(buttonWidth: widest))
      .frame(width: held)
    }
    .buttonStyle(.capsuleGlass)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
      if focused == nil { firstWidth = width }
    }
    .focused(focus, equals: .nextLaunch)
    .accessibilityLabel(first.label)
    .accessibilityIdentifier(Self.identifier(of: first))
  }

  private func nextLaunchWords(_ text: String, short: String) -> some View {
    ViewThatFits(in: .horizontal) {
      if !textSize.isAccessibilitySize { Text(text) }
      Text(short).minimumScaleFactor(0.7)
    }
    .lineLimit(1)
  }

  @ViewBuilder private func watchLiveWords(_ name: String) -> some View {
    Image(systemName: "dot.radiowaves.left.and.right")
    HStack(spacing: 0) {
      Text("Watch Live, ").fixedSize()
      Text(name).lineLimit(1).truncationMode(.tail)
    }
  }

  private static func identifier(of first: TopLineContent.First) -> String {
    if case .watchLive = first { "watchLive" } else { "nextLaunchButton" }
  }

  private var multiview: some View {
    Button(action: onMultiview) {
      HStack(spacing: 14) {
        Image(systemName: "rectangle.split.2x1")
        Text("Multiview")
      }
    }
    .buttonStyle(.capsuleGlass)
    .fixedSize()
    .focused(focus, equals: .multiview)
    .accessibilityIdentifier("galleryMultiview")
  }

  private var search: some View {
    Button(action: onSearch) {
      Image(systemName: "magnifyingglass")
    }
    .buttonStyle(.capsuleGlass)
    .fixedSize()
    .focused(focus, equals: .search)
    .accessibilityLabel("Search")
    .accessibilityIdentifier("gallerySearch")
  }

  private var settings: some View {
    Button(action: onSettings) {
      Image(systemName: "gearshape")
    }
    .buttonStyle(.capsuleGlass)
    .fixedSize()
    .focused(focus, equals: .settings)
    .accessibilityLabel("Settings")
    .accessibilityIdentifier("settingsButton")
  }
}
