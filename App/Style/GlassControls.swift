import SwiftUI

enum GlassMetrics {
  static let buttonHeight: CGFloat = 66
  static let buttonInset: CGFloat = 32
  static let buttonSpacing: CGFloat = 28
  static let outlineWidth: CGFloat = 2
  static let restShadeOpacity = 0.59

  static func contentWidth(buttonWidth: CGFloat) -> CGFloat {
    buttonWidth - 2 * buttonInset
  }
}

private struct GlassSurface<S: InsettableShape>: ViewModifier {
  let shape: S
  let isFocused: Bool
  private let assistive = AssistiveState.shared

  func body(content: Content) -> some View {
    if isFocused {
      content.background(shape.fill(Palette.focusWhite))
    } else if assistive.reduceTransparency || assistive.increaseContrast {
      content
        .background(shape.fill(Palette.solidControl))
        .overlay(outline)
    } else {
      content
        .background(shape.fill(Palette.nearBlack.opacity(GlassMetrics.restShadeOpacity)))
        .glassEffect(.regular, in: shape)
    }
  }

  @ViewBuilder private var outline: some View {
    if assistive.increaseContrast {
      shape.strokeBorder(Palette.coolWhite, lineWidth: GlassMetrics.outlineWidth)
    }
  }
}

extension View {
  func glassSurface(in shape: some InsettableShape, isFocused: Bool = false) -> some View {
    modifier(GlassSurface(shape: shape, isFocused: isFocused))
  }
}

struct CapsuleGlassButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    CapsuleGlassBody(label: configuration.label)
      .pressDip(configuration.isPressed)
  }
}

extension ButtonStyle where Self == CapsuleGlassButtonStyle {
  static var capsuleGlass: CapsuleGlassButtonStyle { CapsuleGlassButtonStyle() }
}

private struct CapsuleGlassBody: View {
  let label: ButtonStyleConfiguration.Label
  @Environment(\.isFocused) private var isFocused
  @ScaledMetric(relativeTo: .body) private var height = GlassMetrics.buttonHeight
  private let assistive = AssistiveState.shared

  var body: some View {
    label
      .typeStyle(.body)
      .lineLimit(1)
      .fixedSize(horizontal: true, vertical: false)
      .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
      .padding(.horizontal, GlassMetrics.buttonInset)
      .frame(minHeight: height)
      .glassSurface(in: Capsule(), isFocused: isFocused)
      .scaleEffect(isFocused && !assistive.reduceMotion ? 1.07 : 1)
      .animation(.easeOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.22), value: isFocused)
  }
}
