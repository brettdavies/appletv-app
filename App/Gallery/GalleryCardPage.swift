import SwiftUI

struct GalleryCardPage<Upper: View>: View {
  let cards: [GalleryCard]
  let focus: FocusState<GalleryFocus?>.Binding
  let start: GalleryFocus?
  let onOpen: (GalleryCard) -> Void
  let upper: Upper

  @Environment(\.dynamicTypeSize) private var textSize
  @State private var position = ScrollPosition(edge: .top)
  @State private var showsCards = false
  @State private var cuts = 0
  private let assistive = AssistiveState.shared

  init(
    cards: [GalleryCard], focus: FocusState<GalleryFocus?>.Binding, start: GalleryFocus?,
    onOpen: @escaping (GalleryCard) -> Void, @ViewBuilder upper: () -> Upper
  ) {
    self.cards = cards
    self.focus = focus
    self.start = start
    self.onOpen = onOpen
    self.upper = upper()
  }

  var body: some View {
    if textSize.isAccessibilitySize { scrolling } else { resting }
  }

  private var resting: some View {
    VStack(alignment: .leading, spacing: 0) {
      upper
      if !cards.isEmpty { cardRow.padding(.top, GalleryCardLayout.gapAboveCards) }
    }
    .padding(.vertical, GalleryCardLayout.screenInset)
  }

  private var peek: CGFloat { cards.isEmpty ? 0 : GalleryCardLayout.cardsPeek }

  private var scrolling: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(alignment: .leading, spacing: 0) {
        upper
          .padding(.top, GalleryCardLayout.screenInset)
          .padding(.bottom, GalleryCardLayout.screenInset - peek)
          .containerRelativeFrame(.vertical) { height, _ in height - peek }
        if !cards.isEmpty { cardRow.padding(.bottom, GalleryCardLayout.screenInset) }
      }
    }
    .scrollPosition($position)
    .scrollDisabled(true)
    .defaultFocus(focus, start, priority: .userInitiated)
    .overlay { if cuts > 0 { FadeIn().id(cuts) } }
    .onChange(of: focus.wrappedValue) { _, new in follow(new) }
  }

  private var cardRow: some View {
    HStack(spacing: GalleryCardLayout.spacing) {
      ForEach(cards) { card in
        GalleryCardButton(card: card) { onOpen(card) }
          .focused(focus, equals: card.focus)
      }
    }
    .padding(.horizontal, StillRow.margin)
    .frame(maxWidth: .infinity, alignment: .leading)
    .focusSection()
  }

  private func follow(_ target: GalleryFocus?) {
    guard let target else { return }
    let onCard = cards.contains { $0.focus == target }
    guard onCard != showsCards else { return }
    showsCards = onCard
    let edge: Edge = onCard ? .bottom : .top
    if assistive.reduceMotion {
      withTransaction(Transaction(animation: nil)) { position.scrollTo(edge: edge) }
      cuts += 1
    } else {
      withAnimation(.easeInOut(duration: 0.3)) { position.scrollTo(edge: edge) }
    }
  }
}

private struct FadeIn: View {
  @State private var opacity = 1.0

  var body: some View {
    Palette.nearBlack
      .opacity(opacity)
      .ignoresSafeArea()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .onAppear { withAnimation(.easeOut(duration: 0.2)) { opacity = 0 } }
  }
}
