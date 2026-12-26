import SwiftUI

enum HelpText {
  struct Line: Identifiable {
    let symbol: String
    let words: String

    var id: String { words }
  }

  static let title = "Help"

  static let lines = [
    Line(symbol: RemoteLabel.controls.symbol, words: "While a launch plays, press Down to see its Moments. Select one to go there."),
    Line(
      symbol: "arrow.left.and.right",
      words: "In Catch Up and the Short Version, press the left or right edge of the remote to change parts."
    ),
    Line(symbol: "speaker.wave.2.fill", words: "In Multiview, move to a picture to hear it."),
    Line(symbol: RemoteLabel.fullScreen.symbol, words: "Select a picture in Multiview to fill the screen. Press Back to return."),
    Line(
      symbol: RemoteLabel.controls.symbol,
      words: "Press Down from the bottom of Multiview to add or remove a picture, or to make one of three large."
    ),
    Line(symbol: "playpause.fill", words: "On Launch Together and Land Together, press Play/Pause to start."),
  ]
}

/// One focus item, so that Back is heard, Right reaches the live notice, and VoiceOver reads every line.
struct HelpPage: View {
  static let width: CGFloat = 1300
  static let largestTextWidth: CGFloat = 1760

  @ScaledMetric(relativeTo: .callout) private var symbolWidth: CGFloat = 56
  @Environment(\.dynamicTypeSize) private var textSize
  @FocusState private var isFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: textSize.isAccessibilitySize ? 20 : 36) {
      Text(HelpText.title)
        .typeStyle(.title1)
        .accessibilityAddTraits(.isHeader)
      ForEach(HelpText.lines) { line in
        HStack(alignment: .firstTextBaseline, spacing: 28) {
          Image(systemName: line.symbol)
            .frame(width: symbolWidth)
            .accessibilityHidden(true)
          Text(line.words).fixedSize(horizontal: false, vertical: true)
        }
        .typeStyle(.callout)
      }
    }
    .foregroundStyle(Palette.coolWhite)
    .frame(
      maxWidth: textSize.isAccessibilitySize ? Self.largestTextWidth : Self.width, maxHeight: .infinity,
      alignment: .topLeading
    )
    .padding(.leading, StillRow.margin)
    .padding(.vertical, 60)
    .ignoresSafeArea()
    .accessibilityElement(children: .combine)
    .focusable()
    .focused($isFocused)
    .onAppear { isFocused = true }
    .accessibilityIdentifier("helpPage")
  }
}
