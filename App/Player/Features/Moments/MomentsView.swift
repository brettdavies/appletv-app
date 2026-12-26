import AdAstraCore
import SwiftUI

struct MomentsView: View {
  static let shortVersionID = "shortVersion"

  let state: MomentsState
  let choose: (Moment) -> Void
  let chooseShortVersion: () -> Void
  @FocusState private var focused: String?
  private let assistive = AssistiveState.shared

  var body: some View {
    let size = MomentsLayout.card(for: assistive.textSize)
    let watchingID = state.watchingID
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: MomentsLayout.spacing) {
          if let card = state.card {
            MomentCard(
              title: card.title, caption: card.detail, spoken: card.spoken, identifier: "shortVersionCard", size: size,
              action: chooseShortVersion
            )
            .id(Self.shortVersionID)
            .focused($focused, equals: Self.shortVersionID)
          }
          ForEach(state.moments) { moment in
            let isWatching = moment.id == watchingID
            MomentCard(
              title: moment.title, caption: isWatching ? "Watching" : moment.clockText,
              spoken: moment.spokenLabel(isWatching: isWatching), identifier: "moment-\(moment.id)", size: size
            ) { choose(moment) }
              .id(moment.id)
              .focused($focused, equals: moment.id)
          }
        }
        .padding(.vertical, MomentsLayout.verticalInset)
      }
      .contentMargins(.horizontal, MomentsLayout.margin, for: .scrollContent)
      // A card scrolled off the left ends one gap short of the margin, so nothing of it may show past that gap. At the
      // right the edge of the next card shows that the row goes on.
      .mask { Rectangle().padding(.leading, MomentsLayout.margin - MomentsLayout.spacing) }
      .onAppear { scroll(proxy) }
      .onChange(of: state.moments.isEmpty) { scroll(proxy) }
      .onChange(of: focused) { previous, current in enter(from: previous, to: current) }
    }
    .padding(.bottom, MomentsLayout.settledBottomInset)
    // As wide as the screen: a narrower row is scrolled further by focus than to the card's margin.
    .frame(width: MomentsLayout.panelWidth)
    .frame(maxHeight: .infinity, alignment: .top)
    .assistiveSettings()
  }

  private func enter(from previous: String?, to current: String?) {
    guard previous == nil, let current, let target = state.focusID, current != target else { return }
    focused = target
  }

  private func scroll(_ proxy: ScrollViewProxy) {
    let ids = (state.card == nil ? [] : [Self.shortVersionID]) + state.moments.map(\.id)
    guard let focusID = state.focusID, let target = ids.firstIndex(of: focusID) else { return }
    let width = MomentsLayout.card(for: assistive.textSize).width
    proxy.scrollTo(ids[MomentsLayout.firstShown(target: target, cardWidth: width)], anchor: .leading)
  }
}

private struct MomentCard: View {
  let title: String
  let caption: String
  let spoken: String
  let identifier: String
  let size: CGSize
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 0) {
        Text(title)
          .typeStyle(.callout)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Text(caption)
          .typeStyle(.captionSmall)
          .lineLimit(1)
      }
      .frame(width: size.width - 2 * 24, height: size.height - 2 * 24, alignment: .topLeading)
      .padding(24)
    }
    .buttonStyle(MomentCardStyle())
    .accessibilityLabel(spoken)
    .accessibilityIdentifier(identifier)
  }
}

private struct MomentCardStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    MomentCardBody(label: configuration.label)
      .pressDip(configuration.isPressed)
  }
}

private struct MomentCardBody: View {
  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.text(.primary, increaseContrast: assistive.increaseContrast))
      .glassSurface(in: RoundedRectangle(cornerRadius: 28), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? 1.07 : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.22), value: isFocused)
  }
}
