import SwiftUI

enum TogetherLayout {
  static let titleTop: CGFloat = 60
  static let menusGap: CGFloat = 24
  static let rowHeight: CGFloat = 76
  static let startHeight: CGFloat = 64
  static let startID = "start"

  static func columns(for size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 2 : 3 }

  /// The large live notice reaches lower than the top of the list.
  static func listTop(for size: DynamicTypeSize, hasNotice: Bool) -> CGFloat {
    size.isAccessibilitySize && hasNotice ? 248 : 172
  }

  static func listWidth(for size: DynamicTypeSize) -> CGFloat { size.isAccessibilitySize ? 840 : 390 }

  static func listX(for size: DynamicTypeSize) -> CGFloat { 1920 - StillRow.margin - listWidth(for: size) }

  static let rowPrefix = "chosen-"

  static func rowID(_ videoID: String) -> String { rowPrefix + videoID }

  static func isList(_ focusID: String) -> Bool { focusID == startID || focusID.hasPrefix(rowPrefix) }
}

/// Two lines of the list's name text plus a little room, for every place in the list: filled, ready-made and empty.
private struct TogetherPlaceHeight: ViewModifier {
  @ScaledMetric(relativeTo: .caption) private var height = TogetherLayout.rowHeight

  func body(content: Content) -> some View { content.frame(height: height) }
}

extension View {
  func togetherPlaceHeight() -> some View { modifier(TogetherPlaceHeight()) }
}
