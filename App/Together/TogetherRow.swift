import AdAstraCore
import SwiftUI

/// A launch in the chosen list. Pressing a chosen one takes it out; the ready-made pair's rows are not buttons.
struct TogetherRow: View {
  let video: Video
  let position: Int?
  let showsStill: Bool
  let focus: FocusState<String?>.Binding
  let onRemove: () -> Void

  var body: some View {
    if let position {
      Button(action: onRemove) { TogetherRowLabel(name: video.shortName, url: pictureURL, showsStill: showsStill, removes: true) }
        .buttonStyle(TogetherRowStyle())
        .focused(focus, equals: TogetherLayout.rowID(video.id))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TogetherWords.listLabel(for: video, position: position))
        .accessibilityIdentifier(TogetherLayout.rowID(video.id))
        .accessibilityAddTraits(.isButton)
    } else {
      TogetherRowLabel(name: video.shortName, url: pictureURL, showsStill: showsStill, removes: false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(video.shortName)
        .accessibilityIdentifier("pair-" + video.id)
    }
  }

  private var pictureURL: URL? { video.images.smallOrWide }
}

struct TogetherEmptyRow: View {
  var body: some View {
    RoundedRectangle(cornerRadius: TogetherRowLabel.corner)
      .strokeBorder(Palette.coolWhite.opacity(0.25), lineWidth: 2)
      .togetherPlaceHeight()
      .accessibilityHidden(true)
  }
}

private struct TogetherRowStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.pressDip(configuration.isPressed)
  }
}

private struct TogetherRowLabel: View {
  static let corner: CGFloat = 14

  let name: String
  let url: URL?
  let showsStill: Bool
  let removes: Bool

  @Environment(\.isFocused) private var isFocused
  private let assistive = AssistiveState.shared

  var body: some View {
    HStack(spacing: 14) {
      if showsStill { TogetherThumb(url: url) }
      Text(name)
        .typeStyle(.captionSmall)
        .lineLimit(2)
        .minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity, alignment: .leading)
      if removes { Image(systemName: "xmark").imageScale(.small) }
    }
    .foregroundStyle(isFocused ? Palette.nearBlack : Palette.coolWhite)
    .padding(.horizontal, 12)
    .togetherPlaceHeight()
    .background {
      let shape = RoundedRectangle(cornerRadius: Self.corner)
      if assistive.increaseContrast {
        Color.clear.glassSurface(in: shape, isFocused: isFocused)
      } else {
        shape.fill(isFocused ? Palette.focusWhite : Palette.coolWhite.opacity(0.14))
      }
    }
  }
}

private struct TogetherThumb: View {
  let url: URL?

  @Environment(\.displayScale) private var displayScale
  @State private var picture: UIImage?

  var body: some View {
    Group {
      if let picture {
        Image(uiImage: picture).resizable().scaledToFill()
      } else {
        Palette.stillGray
      }
    }
    .frame(width: 80, height: 45)
    .clipShape(RoundedRectangle(cornerRadius: 6))
    .task(id: url) {
      guard let url else { return }
      picture = await ImageStore.shared.image(at: url, maxPixelSize: Int(80 * displayScale))
    }
  }
}
