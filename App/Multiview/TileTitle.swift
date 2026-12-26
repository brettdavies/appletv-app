import AdAstraCore
import SwiftUI

struct TileTitle: View {
  let tile: TileModel
  let hasSound: Bool
  let width: CGFloat
  let height: CGFloat
  var moment: String?
  var insets = TitleInsets(leading: 0, trailing: 0)

  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  private var isLiveNow: Bool { tile.video.isLive && tile.phase == .playing }
  private var headsUp: String? { isLiveNow ? tile.headsUp : nil }
  private var usable: CGFloat { width - insets.leading - insets.trailing }

  var body: some View {
    Group {
      if let moment {
        MomentLine(largestText: textSize.isAccessibilitySize) {
          Text(tile.video.shortName).typeStyle(.caption).lineLimit(1).truncationMode(.tail)
          momentSpeaker.fixedSize()
          Text(moment).typeStyle(.label).fixedSize().frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).clipped()
        }
      } else if let headsUp, TileLayout.isNarrow(usable) {
        HStack(spacing: 12) {
          speaker
          if tile.behind == nil { LiveBadge().fixedSize() }
          ViewThatFits(in: .horizontal) {
            Text(headsUp)
            Text(TileWords.short(headsUp)).minimumScaleFactor(0.8)
          }
          .typeStyle(.caption).lineLimit(1).truncationMode(.tail)
        }
      } else {
        FittedTitle(tile.video.shortName, limit: usable - speakerWidth, scale: .caption) {
          accessories(headsUp)
        }
      }
    }
    .foregroundStyle(Palette.text(hasSound ? .primary : .unheard, increaseContrast: assistive.increaseContrast))
    .frame(width: usable, height: height, alignment: .leading)
    .padding(.leading, insets.leading)
    .frame(width: width, alignment: .leading)
  }

  private var speakerWidth: CGFloat { hasSound ? 44 : 0 }

  @ViewBuilder private var speaker: some View {
    if hasSound { Image(systemName: "speaker.wave.2.fill").imageScale(.small) }
  }

  /// `MomentLine` reads its three subviews by position, so the speaker's place is held when there is no sound.
  @ViewBuilder private var momentSpeaker: some View {
    if hasSound { speaker } else { Color.clear.frame(width: 0, height: 0) }
  }

  private func accessories(_ label: String?) -> some View {
    HStack(spacing: 12) {
      speaker
      if isLiveNow, tile.behind == nil { LiveBadge() }
      if let words = label ?? (isLiveNow ? tile.behind : nil) { Text(words).typeStyle(.label) }
    }
  }
}

/// Lays out a name, a speaker and an event on one line, and gives the event a width of zero where the rule says it leaves.
private struct MomentLine: Layout {
  let largestText: Bool

  private let gap: CGFloat = 12

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let natural = sizes.map(\.width).reduce(0, +) + gap * 2
    return CGSize(width: proposal.width ?? natural, height: sizes.map(\.height).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let speaker = sizes[1].width > 0 ? sizes[1].width + gap : 0
    let fit = TogetherRules.momentFit(
      name: sizes[0].width, event: sizes[2].width, room: bounds.width - speaker, gap: gap, largestText: largestText
    )
    let widths: (name: CGFloat, event: CGFloat) =
      switch fit {
      case .whole: (sizes[0].width, sizes[2].width)
      case let .cutName(width): (width, sizes[2].width)
      case .nameOnly: (min(sizes[0].width, bounds.width - speaker), 0)
      }
    var x = bounds.minX
    for (index, width) in [widths.name, sizes[1].width, widths.event].enumerated() {
      subviews[index].place(
        at: CGPoint(x: x, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: width, height: bounds.height)
      )
      x += width + (width > 0 || index == 0 ? gap : 0)
    }
  }
}
