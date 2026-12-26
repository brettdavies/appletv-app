import SwiftUI

extension View {
  /// The dip of a pressed button, on top of what focus does to its size.
  func pressDip(_ isPressed: Bool) -> some View {
    modifier(PressDip(isPressed: isPressed))
  }
}

struct PressDip: ViewModifier {
  let isPressed: Bool
  private let assistive = AssistiveState.shared

  static func scale(isPressed: Bool, reduceMotion: Bool) -> CGFloat {
    isPressed && !reduceMotion ? 0.95 : 1
  }

  func body(content: Content) -> some View {
    content
      .scaleEffect(Self.scale(isPressed: isPressed, reduceMotion: assistive.reduceMotion))
      .animation(.easeOut(duration: 0.1), value: isPressed)
  }
}
