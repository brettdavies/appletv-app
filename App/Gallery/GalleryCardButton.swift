import SwiftUI

struct GalleryCardButton: View {
  let card: GalleryCard
  let action: () -> Void

  var body: some View {
    Button(action: action) { GalleryCardLabel(card: card) }
      .buttonStyle(GalleryCardButtonStyle())
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(card.spoken)
      .accessibilityIdentifier(card.identifier)
      .accessibilityAddTraits(.isButton)
  }
}

private struct GalleryCardLabel: View {
  let card: GalleryCard

  @Environment(\.isFocused) private var isFocused
  @Environment(\.dynamicTypeSize) private var textSize
  @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 54
  private let assistive = AssistiveState.shared

  private var isLarge: Bool { textSize.isAccessibilitySize }

  var body: some View {
    let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(spacing: 28))
    layout {
      card.image
        .font(.system(size: iconSize * 0.75, weight: .light))
        .frame(width: iconSize, height: iconSize, alignment: isLarge ? .leading : .center)
      VStack(alignment: .leading, spacing: 0) {
        Text(card.name)
          .typeStyle(.headline)
        Text(card.line)
          .typeStyle(.captionSmall)
          .foregroundStyle(lineColor)
          .lineLimit(isLarge ? nil : 1)
          .minimumScaleFactor(isLarge ? 1 : 0.9)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, isLarge ? 36 : GlassMetrics.buttonInset)
    .padding(.vertical, isLarge ? 36 : 0)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var lineColor: Color {
    if isFocused { return Palette.nearBlack.opacity(assistive.increaseContrast ? 1 : 0.8) }
    return Palette.text(.supporting, increaseContrast: assistive.increaseContrast)
  }
}

private struct GalleryCardButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    GalleryCardBody(label: configuration.label)
      .pressDip(configuration.isPressed)
  }
}

private struct GalleryCardBody: View {
  static let lift: CGFloat = 1.05

  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
      .frame(width: GalleryCardLayout.width)
      .frame(minHeight: GalleryCardLayout.height(largeText: textSize.isAccessibilitySize))
      .glassSurface(in: RoundedRectangle(cornerRadius: GalleryCardLayout.cornerRadius), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? Self.lift : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.22), value: isFocused)
  }
}

private extension GalleryCard {
  var image: Image { isDrawing ? Image(icon) : Image(systemName: icon) }
}
