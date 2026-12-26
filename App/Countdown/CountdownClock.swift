import AdAstraCore
import SwiftUI

struct CountdownClock: View {
  /// D-DIN's widest digit. The two digits that change every second share its width, so the clock doesn't shake.
  private static let digitWidth: CGFloat = 0.512
  /// The empty space D-DIN leaves at the left of a digit.
  private static let leftBearing: CGFloat = 0.05
  /// Centers the digits between the lines above and below: their line box has more empty space above than below.
  private static let rise: CGFloat = 0.15

  let words: CountdownWords
  let isResting: Bool

  private let assistive = AssistiveState.shared

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if words.main != nil {
        VStack(alignment: .leading, spacing: 0) {
          if let heading = words.heading {
            Text(heading)
              .typeStyle(.callout)
              .foregroundStyle(isResting ? color : Palette.coolWhite)
          }
          main
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.spoken ?? "")
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("countdownClock")
      }
      if let detail = words.detail {
        Text(detail)
          .typeStyle(.callout)
          .foregroundStyle(color)
          .accessibilityIdentifier("countdownDetail")
      }
    }
    .foregroundStyle(color)
  }

  private var color: Color {
    Palette.text(isResting ? .unheard : .supporting, increaseContrast: assistive.increaseContrast)
  }

  @ViewBuilder private var main: some View {
    if let main = words.main {
      if words.showsClock {
        digits(main)
      } else {
        Text(main)
          .typeStyle(isResting ? .title2 : .display)
          .padding(.vertical, 8)
      }
    }
  }

  private func digits(_ text: String) -> some View {
    let scale: TypeScale = isResting ? .clockResting : .clock
    return HStack(spacing: 0) {
      ForEach(Array(text.enumerated()), id: \.offset) { index, character in
        Text(String(character))
          .frame(width: index < text.count - 2 ? nil : Self.digitWidth * scale.size)
      }
    }
    .typeStyle(scale)
    .foregroundStyle(Palette.text(isResting ? .unheard : .primary, increaseContrast: assistive.increaseContrast))
    .fixedSize()
    .offset(x: -Self.leftBearing * scale.size, y: -Self.rise * scale.size)
  }
}
