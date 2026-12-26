import AdAstraCore
import Observation
import SwiftUI

@MainActor @Observable
final class ReconnectingDisplay {
  enum Mode { case hidden, dimmed, dark }

  static let spotSeconds = 30.0

  var mode = Mode.hidden
  var title = ""
  var leaveLabel = "Go Back"
  var lostAt = Date.distantPast
  var secondsDown = 0.0
  var swaps = 0
  var failures = 0

  var spot: Int {
    Int(max(0, secondsDown - Reconnector.quickSpan) / Self.spotSeconds) % ReconnectingCover.spots.count
  }
}

struct ReconnectingOverlay: View {
  let display: ReconnectingDisplay

  #if DEBUG
  private var readout: String {
    "mode=\(display.mode) swaps=\(display.swaps) failures=\(display.failures) open=\(StreamPlayer.openCount)"
  }
  #endif

  var body: some View {
    ZStack {
      if display.mode == .dimmed {
        Color.black.opacity(0.6).ignoresSafeArea()
        VStack(spacing: 24) {
          ProgressView()
          Text("Reconnecting").typeStyle(.headline).foregroundStyle(Palette.coolWhite)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Reconnecting")
        .accessibilityIdentifier("reconnecting")
      }
      #if DEBUG
      DebugReadout(identifier: "reconnectState", value: readout)
      #endif
    }
  }
}

struct ReconnectingCover: View {
  struct Spot {
    let alignment: Alignment
    let edge: Edge.Set
  }

  static let spots = [
    Spot(alignment: .bottomLeading, edge: .bottom),
    Spot(alignment: .bottomTrailing, edge: .bottom),
    Spot(alignment: .topTrailing, edge: .top),
    Spot(alignment: .topLeading, edge: .top),
  ]

  let display: ReconnectingDisplay
  let onLeave: () -> Void
  @State private var shownSpot: Int
  @State private var opacity = 1.0
  private let assistive = AssistiveState.shared

  init(display: ReconnectingDisplay, onLeave: @escaping () -> Void) {
    self.display = display
    self.onLeave = onLeave
    _shownSpot = State(initialValue: display.spot)
  }

  var body: some View {
    let spot = Self.spots[shownSpot]
    ZStack {
      Palette.restBlack.ignoresSafeArea()
      block
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: spot.alignment)
        .padding(.horizontal, 80)
        .padding(spot.edge, spot.edge == .top ? 120 : 140)
        .opacity(opacity)
    }
    .onChange(of: display.spot) { _, next in move(to: next) }
  }

  private func move(to next: Int) {
    if assistive.reduceMotion {
      withAnimation(.easeOut(duration: 0.3)) {
        opacity = 0
      } completion: {
        shownSpot = next
        withAnimation(.easeIn(duration: 0.3)) { opacity = 1 }
      }
    } else {
      withAnimation(.easeInOut(duration: 0.65)) { shownSpot = next }
    }
  }

  private var block: some View {
    VStack(alignment: .leading, spacing: 32) {
      VStack(alignment: .leading, spacing: 12) {
        Text(display.title).typeStyle(.title3)
        Text(message).typeStyle(.callout)
      }
      .accessibilityElement(children: .combine)
      Button(display.leaveLabel, action: onLeave)
        .buttonStyle(.capsuleGlass)
        .accessibilityIdentifier("reconnectLeave")
    }
    .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
    .frame(maxWidth: 900, alignment: .leading)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("reconnectCover")
  }

  private var message: String {
    let time = display.lostAt.formatted(date: .omitted, time: .shortened)
    return "Reconnecting. The stream dropped at \(time).\nVideo starts again automatically when it comes back."
  }
}
