import SwiftUI

struct TogetherStartStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    TogetherStartLabel(label: configuration.label)
      .pressDip(configuration.isPressed)
  }
}

private struct TogetherStartLabel<Label: View>: View {
  let label: Label

  @Environment(\.isFocused) private var isFocused
  @Environment(\.isEnabled) private var isEnabled
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
      .frame(maxWidth: .infinity, minHeight: TogetherLayout.startHeight)
      .background {
        if assistive.increaseContrast {
          Color.clear.glassSurface(in: Capsule(), isFocused: isFocused)
        } else {
          Capsule()
            .fill(isFocused ? Palette.focusWhite : Palette.coolWhite.opacity(0.14))
            .overlay {
              Capsule().strokeBorder(Palette.coolWhite.opacity(isFocused ? 0 : 0.35), lineWidth: 2)
            }
        }
      }
      .opacity(isEnabled ? 1 : 0.35)
  }
}
