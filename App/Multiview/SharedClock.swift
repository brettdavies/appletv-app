import AdAstraCore
import Observation
import SwiftUI

/// What the shared clock and the moment names show; set once a second and after each start.
@MainActor @Observable
final class SharedClock {
  private(set) var isVisible = false
  private(set) var text = ""
  private(set) var spoken = ""
  private(set) var mode = TogetherMode.launch
  private(set) var usesTerms = false
  private(set) var names: [String: String] = [:]
  private(set) var clocks: [String: Double] = [:]

  func update(
    seconds: Double?, names: [String: String], clocks: [String: Double], mode: TogetherMode, usesTerms: Bool
  ) {
    let visible = seconds != nil
    if isVisible != visible { isVisible = visible }
    let words = seconds.map { TogetherRules.clockText($0, mode: mode, usesTerms: usesTerms) } ?? ""
    if text != words { text = words }
    let said = seconds.map { TogetherRules.clockSpoken($0, mode: mode, usesTerms: usesTerms) } ?? ""
    if spoken != said { spoken = said }
    if self.mode != mode { self.mode = mode }
    if self.usesTerms != usesTerms { self.usesTerms = usesTerms }
    if self.names != names { self.names = names }
    if self.clocks != clocks { self.clocks = clocks }
  }

  var label: String { mode == .launch ? "Launch clock" : "Landing clock" }

  func hide() {
    update(seconds: nil, names: [:], clocks: [:], mode: .launch, usesTerms: false)
  }
}

struct SharedClockView: View {
  let clock: SharedClock
  let frame: TileRect

  var body: some View {
    if clock.isVisible {
      SharedClockText(clock: clock)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, TogetherRules.clockInset(mode: clock.mode, usesTerms: clock.usesTerms))
        .frame(width: frame.width)
        .fixedSize(horizontal: false, vertical: true)
        .frame(height: frame.height)
        .offset(x: frame.x, y: frame.y)
    }
  }
}

struct SharedClockText: View {
  let clock: SharedClock

  var body: some View {
    Text(clock.text)
      .typeStyle(.headline)
      .foregroundStyle(Palette.coolWhite)
      .lineLimit(1)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(clock.label)
      .accessibilityValue(clock.spoken)
      .accessibilityIdentifier("sharedClock")
  }
}

#if DEBUG
struct TogetherReadout: View {
  let clock: SharedClock

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      DebugReadout(identifier: "togetherState", value: value)
    }
  }

  private var value: String {
    let list = clock.clocks.sorted { $0.key < $1.key }.map { "\($0.key):\(String(format: "%.2f", $0.value))" }
    return "clocks=\(list.joined(separator: ","))"
  }
}
#endif
