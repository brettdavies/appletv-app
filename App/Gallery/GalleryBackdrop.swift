import AdAstraCore
import SwiftUI
import UIKit

struct GalleryBackdrop: View {
  static let pictureSize = 1920
  static let longTitleLength = 40

  let video: Video?

  @State private var shown: Shown?
  @State private var tint = FootageTint.fallback
  private let assistive = AssistiveState.shared

  private struct Shown {
    let id: String
    let image: UIImage
  }

  var body: some View {
    ZStack {
      tint.color
      Color.clear.overlay {
        if let shown {
          Image(uiImage: shown.image)
            .resizable()
            .scaledToFill()
            .id(shown.id)
            .transition(.opacity)
        }
      }
      .clipped()
      GalleryVeil(tint: tint, isLongTitle: (video?.title.count ?? 0) > Self.longTitleLength)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
    .task(id: video?.id) { await load() }
  }

  private func load() async {
    guard let video else {
      swap(to: nil, tint: .fallback)
      return
    }
    let wide = video.images.wideOrSmall
    let small = video.images.smallOrWide
    async let picture = loadPicture(wide)
    async let footageTint = loadTint(small)
    let (image, newTint) = await (picture, footageTint)
    guard !Task.isCancelled else { return }
    swap(to: image.map { Shown(id: video.id, image: $0) }, tint: newTint)
  }

  private func loadPicture(_ url: URL?) async -> UIImage? {
    guard let url else { return nil }
    return await ImageStore.shared.image(at: url, maxPixelSize: Self.pictureSize)
  }

  private func loadTint(_ url: URL?) async -> FootageTint {
    guard let url else { return .fallback }
    return await ImageStore.shared.tint(at: url)
  }

  private func swap(to picture: Shown?, tint newTint: FootageTint) {
    withAnimation(.easeInOut(duration: assistive.reduceMotion ? ReducedMotion.duration : 0.55)) {
      shown = picture
      tint = newTint
    }
  }
}

private struct GalleryVeil: View {
  let tint: FootageTint
  let isLongTitle: Bool

  private static let textEnd = (StillRow.margin + GalleryHero.width) / 1920

  var body: some View {
    let color = tint.color
    ZStack {
      EllipticalGradient(
        stops: [.init(color: color.opacity(0.86), location: 0.3), .init(color: color.opacity(0), location: 1)],
        center: .topTrailing, startRadiusFraction: 0, endRadiusFraction: 0.27
      )
      LinearGradient(
        stops: [.init(color: color.opacity(0.66), location: 0), .init(color: color.opacity(0), location: 0.19)],
        startPoint: .top, endPoint: .bottom
      )
      LinearGradient(
        stops: [
          .init(color: color, location: 0.1), .init(color: color.opacity(0.88), location: 0.33),
          .init(color: color.opacity(0.3), location: 0.54), .init(color: color.opacity(0), location: 0.72),
        ],
        startPoint: .bottom, endPoint: .top
      )
      LinearGradient(stops: leftStops(color), startPoint: .leading, endPoint: .trailing)
      smallText(color)
    }
  }

  /// Behind the facts and the guest line, full strength to the end of their longest line: the least that leaves them
  /// 4.5:1 over white footage.
  private func smallText(_ color: Color) -> some View {
    LinearGradient(
      stops: [.init(color: color.opacity(0.72), location: 0.64), .init(color: color.opacity(0), location: 0.84)],
      startPoint: .bottom, endPoint: .top
    )
    .mask {
      LinearGradient(
        stops: [.init(color: .black, location: Self.textEnd), .init(color: .clear, location: 1)],
        startPoint: .leading, endPoint: .trailing
      )
    }
  }

  private func leftStops(_ color: Color) -> [Gradient.Stop] {
    if isLongTitle {
      return [
        .init(color: color.opacity(0.86), location: 0), .init(color: color.opacity(0.78), location: 0.66),
        .init(color: color.opacity(0), location: 0.9),
      ]
    }
    return [
      .init(color: color.opacity(0.78), location: 0), .init(color: color.opacity(0.5), location: 0.32),
      .init(color: color.opacity(0), location: 0.58),
    ]
  }
}
