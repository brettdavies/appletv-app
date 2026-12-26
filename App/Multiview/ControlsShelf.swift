import AdAstraCore
import SwiftUI

struct ControlsShelf: View {
  static let top: CGFloat = 596
  static let margin: CGFloat = 80

  let multiview: MultiviewModel
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  private let assistive = AssistiveState.shared

  var body: some View {
    let controls = multiview.controls
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 40) {
        ShelfTitle(multiview: multiview, id: controls.subjectID, title: controls.title)
        Spacer(minLength: 0)
        if multiview.together.readout.isVisible {
          SharedClockText(clock: multiview.together.readout).fixedSize().layoutPriority(1)
        }
        if let label = remoteLabel { RemoteLabelView(label: label).layoutPriority(1) }
      }
      #if DEBUG
      .overlay(alignment: .topLeading) {
        DebugReadout(identifier: "controlsRemoteLabel", value: remoteLabel?.words ?? "none")
      }
      #endif
      .padding(.horizontal, Self.margin)
      Text(controls.heading)
        .typeStyle(.small)
        .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
        .lineLimit(1)
        .truncationMode(.tail)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("addVideoHeading")
        .padding(.horizontal, Self.margin)
      ScrollView(.vertical) {
        VStack(alignment: .leading, spacing: 0) {
          AddVideoRow(
            videos: controls.row, emptyWords: AddVideoRow.emptyWords(in: multiview), services: multiview.services,
            focus: focus, pending: $pending, backHint: multiview.backHintTarget,
            isReplacing: controls.replaces, onChoose: { multiview.add($0) }
          )
          ButtonsRow(
            buttons: controls.buttons, focus: focus, pending: $pending,
            backHint: multiview.backHintTarget, onPress: { multiview.perform($0) }
          )
        }
        .padding(.horizontal, Self.margin)
      }
    }
    .frame(width: 1920, height: 1020 - Self.top, alignment: .topLeading)
    .offset(y: Self.top)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("controlsShelf")
  }

  /// With one picture Back leaves Multiview, so Done would lie; Select on that picture is what the remote offers.
  private var remoteLabel: RemoteLabel? {
    if multiview.canCloseControls { return .done }
    guard case .tile = focus.wrappedValue, multiview.showsFullScreenHint else { return nil }
    return .fullScreen
  }
}

private struct ButtonsRow: View {
  private static let removeGap: CGFloat = 120

  let buttons: [ControlButton]
  var focus: FocusState<MultiviewFocus?>.Binding
  @Binding var pending: MultiviewFocus?
  let backHint: MultiviewFocus?
  let onPress: (ControlButton) -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: GlassMetrics.buttonSpacing) {
        ForEach(buttons, id: \.self) { button in
          if button == .remove { Spacer(minLength: Self.removeGap) }
          Button(button.title) { onPress(button) }
            .buttonStyle(.capsuleGlass)
            .accessibilityHint(backHint == .button(button) ? ControlRules.pressBackWhenDone : "")
            .accessibilityIdentifier("control-\(button.rawValue)")
            .multiviewFocus(.button(button), focus, pending: $pending)
        }
      }
      .padding(.vertical, 16)
      .frame(minWidth: 1920 - 2 * ControlsShelf.margin, alignment: .leading)
    }
    .scrollClipDisabled()
    .focusSection()
  }
}

private struct ShelfTitle: View {
  let multiview: MultiviewModel
  let id: String?
  let title: String

  var body: some View {
    HStack(spacing: 20) {
      Text(title)
        .typeStyle(.headline)
        .foregroundStyle(Palette.coolWhite)
        .lineLimit(1)
        .truncationMode(.tail)
      if let tile = id.flatMap(multiview.tile) { ShelfStatus(tile: tile, showsProgress: !multiview.together.isOn) }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("controlsTitle")
  }
}

/// The one part of the shelf that changes every second.
private struct ShelfStatus: View {
  let tile: TileModel
  let showsProgress: Bool
  private let assistive = AssistiveState.shared

  var body: some View {
    HStack(spacing: 20) {
      if let words = TileWords.status(tile.phase) {
        Text(words)
      } else if tile.video.isLive {
        if let behind = tile.behind { Text(behind) } else { LiveBadge() }
      } else if showsProgress, let progress = tile.readout.progress {
        Text(progress)
      }
      if tile.phase == .playing, tile.video.isLive, let headsUp = tile.headsUp {
        Text(headsUp).accessibilityLabel(LaunchWords.spoken(headsUp))
      }
    }
    .typeStyle(.caption)
    .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
    .lineLimit(1)
    .accessibilityIdentifier("controlsStatus")
  }
}
