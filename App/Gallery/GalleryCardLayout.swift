import SwiftUI

enum GalleryCardLayout {
  static let width: CGFloat = 560
  static let spacing: CGFloat = 40
  static let cornerRadius: CGFloat = 30
  static let gapAboveCards: CGFloat = 24
  static let screenInset: CGFloat = 60

  /// How much of the cards shows under the row at the largest text, so that they are not missed.
  static let cardsPeek: CGFloat = 38

  /// A still, 14 under it, two title lines of 32 and a kind line of 34: the row's height with the longest titles.
  static let rowHeight: CGFloat = 292

  static func height(largeText: Bool) -> CGFloat { largeText ? 460 : 132 }

  /// How much of the backdrop the cards' page hides once focus is on a card at the largest text.
  static let cardsShade = 0.72

  /// Under the top line, 113 high at the largest text, a three-line title (358) fits only with this gap at 15 or less.
  static func gapBelowBand(_ size: DynamicTypeSize) -> CGFloat { size.isAccessibilitySize ? 15 : 8 }

  /// Above the default size the title and captions grow while the card does not, so this gap gives way too.
  static func gapAboveRow(_ size: DynamicTypeSize) -> CGFloat {
    if size.isAccessibilitySize { return 24 }
    return isTrimmed(size) ? 16 : 40
  }

  private static func isTrimmed(_ size: DynamicTypeSize) -> Bool { size > .large && !size.isAccessibilitySize }
}
