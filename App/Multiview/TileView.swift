import AdAstraCore
import SwiftUI
import UIKit

struct TileView: View {
  let multiview: MultiviewModel
  let tile: TileModel
  let frame: TileFrame
  let showsTitle: Bool

  @State private var still: UIImage?
  private let assistive = AssistiveState.shared

  private var hasSound: Bool { multiview.soundID == tile.id }
  private var fade: Animation { .titleFade(reduceMotion: assistive.reduceMotion) }

  var body: some View {
    picture
      .frame(width: frame.picture.width, height: frame.picture.height)
      .overlay { outline }
      .overlay(alignment: .topLeading) { title }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(multiview.spoken(tile))
      .accessibilityHint(
        ControlRules.tileHint(
          opensFullScreen: multiview.promisesFullScreen(tile), opensControlsOnDown: multiview.opensControlsOnDown(tile.id),
          isChoosing: multiview.incoming != nil
        )
      )
      .accessibilityIdentifier("tile-\(tile.id)")
      .accessibilityAddTraits(.isButton)
  }

  private var picture: some View {
    ZStack {
      Palette.nearBlack
      TilePicture(tile: tile, isAttached: tile.isAttached, swaps: tile.swaps)
      stillImage
      if tile.showsSpinner, tile.phase != .reconnecting { ProgressView() }
      trouble
    }
    .task(id: tile.id) { await loadStill() }
  }

  private var stillImage: some View {
    cover
      .opacity(tile.showsPicture ? 0 : 1)
      .animation(tile.isCovered ? nil : fade, value: tile.showsPicture)
  }

  @ViewBuilder private var cover: some View {
    if let still {
      Image(uiImage: still).resizable().scaledToFill().clipped()
    } else {
      Palette.nearBlack
    }
  }

  @ViewBuilder private var trouble: some View {
    if let words = TileWords.status(tile.phase) {
      ZStack {
        Palette.nearBlack.opacity(0.72)
        VStack(spacing: 16) {
          if tile.phase == .reconnecting { ProgressView() }
          Text(words)
            .typeStyle(.callout)
            .foregroundStyle(Palette.coolWhite)
        }
      }
      .transition(.opacity)
    }
  }

  private var outline: some View {
    let thin = multiview.quietsOutline && !assistive.increaseContrast
    return RoundedRectangle(cornerRadius: 6)
      .strokeBorder(Palette.focusWhite, lineWidth: thin ? 2 : TileLayout.outlineWidth)
      .opacity(multiview.outlinedID == tile.id ? (thin ? 0.5 : 1) : 0)
      .padding(-(TileLayout.outlineGap + TileLayout.outlineWidth))
      .animation(fade, value: thin)
  }

  private var insets: TitleInsets {
    guard let index = multiview.session.index(of: tile.id) else { return TitleInsets(leading: 0, trailing: 0) }
    return TogetherRules.titleInsets(
      forPicture: index, ofPictures: multiview.tiles.count,
      mode: multiview.together.isOn ? multiview.together.mode : nil, usesTerms: multiview.together.usesTerms
    )
  }

  private var title: some View {
    let moment = multiview.together.readout.names[tile.id]
    return TileTitle(
      tile: tile, hasSound: hasSound, width: frame.picture.width, height: frame.strip, moment: moment, insets: insets
    )
    .offset(y: frame.picture.height + TileLayout.titleGap)
    .opacity(showsTitle && (multiview.holdsTitles || tile.holdsTitle || moment != nil) ? 1 : 0)
    .animation(fade, value: multiview.holdsTitles)
    .animation(fade, value: showsTitle)
  }

  private func loadStill() async {
    guard let url = tile.video.images.wide else { return }
    still = await ImageStore.shared.image(at: url, maxPixelSize: 960)
  }
}
