import SwiftUI

struct StillRowButtonStyle: ButtonStyle {
  let stillWidth: CGFloat

  func makeBody(configuration: Configuration) -> some View {
    StillRowButtonBody(label: configuration.label, stillWidth: stillWidth)
      .pressDip(configuration.isPressed)
  }
}

private struct StillRowButtonBody: View {
  static let lift: CGFloat = 1.1
  static let cornerRadius: CGFloat = 14

  let label: ButtonStyleConfiguration.Label
  let stillWidth: CGFloat
  @Environment(\.isFocused) private var isFocused
  private let assistive = AssistiveState.shared

  private var stillHeight: CGFloat { (stillWidth * 9 / 16).rounded() }
  private var scale: CGFloat { isFocused && !assistive.reduceMotion ? Self.lift : 1 }

  var body: some View {
    label
      .overlay(alignment: .top) { ring }
      .scaleEffect(scale, anchor: .topLeading)
      .offset(x: (1 - scale) * stillWidth / 2, y: (1 - scale) * stillHeight / 2)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.26), value: isFocused)
  }

  private var ring: some View {
    RoundedRectangle(cornerRadius: Self.cornerRadius)
      .strokeBorder(Palette.focusWhite, lineWidth: 4)
      .frame(width: stillWidth, height: stillHeight)
      .opacity(isFocused ? 1 : 0)
  }
}
