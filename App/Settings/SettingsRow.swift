import SwiftUI

struct SettingsRowStyle: ButtonStyle {
  static let width: CGFloat = 960

  func makeBody(configuration: Configuration) -> some View {
    SettingsRowBody(label: configuration.label)
      .pressDip(configuration.isPressed)
  }
}

private struct SettingsRowBody: View {
  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  @ScaledMetric(relativeTo: .body) private var size: CGFloat = 31
  @ScaledMetric(relativeTo: .body) private var height: CGFloat = 92
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .font(.system(size: size, weight: .medium))
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
      .padding(.horizontal, 36)
      .frame(maxWidth: SettingsRowStyle.width, minHeight: height, alignment: .leading)
      .glassSurface(in: RoundedRectangle(cornerRadius: 24), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? 1.03 : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.22), value: isFocused)
  }
}

struct SettingsRowLabel: View {
  let title: String
  var value: String?

  var body: some View {
    HStack {
      Text(title)
      Spacer(minLength: 24)
      if let value { Text(value) }
    }
  }
}
