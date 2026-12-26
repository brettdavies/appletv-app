import SwiftUI
import UIKit

struct StillCard: View {
  let title: String
  let kind: String
  let pictureURL: URL?
  let isLive: Bool
  let progress: Double?
  var width: CGFloat = 320
  var titleLines = 2
  var kindLines = 1
  var isDimmed = false
  var isChosen = false

  private static let frameShape = RoundedRectangle(cornerRadius: 14)
  private static let dimmedOpacity = 0.32
  private static let dimmedCaptionOpacity = 0.62

  @Environment(\.displayScale) private var displayScale
  @State private var picture: UIImage?
  private let assistive = AssistiveState.shared

  private var height: CGFloat { (width * 9 / 16).rounded() }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      still
      captions
    }
    .frame(width: width, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(kind.isEmpty && !isLive ? title : "\(title), \(isLive ? "live broadcast" : kind)")
    .task(id: pictureURL) { await loadPicture() }
  }

  private var still: some View {
    Color.clear
      .frame(width: width, height: height)
      .background { backdrop }
      .overlay(alignment: .topLeading) {
        if isLive { LiveBadge().padding(12) }
      }
      .overlay(alignment: .bottom) {
        if let progress, progress > 0, !isLive {
          ProgressBar(fraction: progress)
            .padding(.horizontal, 14)
            .padding(.bottom, 13)
        }
      }
      .opacity(isDimmed ? Self.dimmedOpacity : 1)
      .grayscale(isDimmed ? 1 : 0)
      .clipShape(Self.frameShape)
      .overlay { if isChosen { chosenOutline } }
      .overlay(alignment: .topTrailing) { if isChosen { chosenCheck } }
  }

  private var chosenOutline: some View {
    Self.frameShape.strokeBorder(Palette.coolWhite, lineWidth: assistive.increaseContrast ? 4 : 2)
  }

  private var chosenCheck: some View {
    Image(systemName: "checkmark.circle.fill")
      .symbolRenderingMode(.palette)
      .foregroundStyle(Palette.nearBlack, Palette.coolWhite)
      .font(.system(size: 40))
      .padding(12)
  }

  @ViewBuilder private var backdrop: some View {
    if let picture {
      Image(uiImage: picture)
        .resizable()
        .scaledToFill()
    } else {
      Self.frameShape
        .fill(Palette.stillGray)
        .overlay {
          Self.frameShape.strokeBorder(Palette.coolWhite.opacity(0.2), lineWidth: 2)
        }
    }
  }

  private var captions: some View {
    let color =
      isDimmed
        ? Palette.coolWhite.opacity(assistive.increaseContrast ? 1 : Self.dimmedCaptionOpacity)
        : Palette.text(.supporting, increaseContrast: assistive.increaseContrast)
    return VStack(alignment: .leading, spacing: 0) {
      Text(title)
        .typeStyle(.caption)
        .lineLimit(titleLines)
        .truncationMode(.tail)
      if !kind.isEmpty {
        Text(kind)
          .typeStyle(.captionSmall)
          .lineLimit(kindLines)
      }
    }
    .foregroundStyle(color)
  }

  private func loadPicture() async {
    picture = nil
    guard let pictureURL else { return }
    let loaded = await ImageStore.shared.image(at: pictureURL, maxPixelSize: Int(width * displayScale))
    guard !Task.isCancelled else { return }
    picture = loaded
  }
}

private struct ProgressBar: View {
  let fraction: Double

  var body: some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.4))
        Capsule()
          .fill(Palette.coolWhite)
          .frame(width: proxy.size.width * min(max(fraction, 0), 1))
      }
    }
    .frame(height: 6)
  }
}
