import AdAstraCore
import SwiftUI

struct TogetherList: View {
  let plan: TogetherPlan
  let removedLine: String?
  let apartLine: String?
  let focus: FocusState<String?>.Binding
  let defaultTarget: String?
  let top: CGFloat
  let onRemove: (Video) -> Void
  let onStart: () -> Void

  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  private var isLarge: Bool { textSize.isAccessibilitySize }

  var body: some View {
    ViewThatFits(in: .vertical) {
      panel(scrolls: false)
      panel(scrolls: true)
    }
    .padding(.top, top)
    .padding(.bottom, StillRow.margin / 2)
    .frame(maxHeight: .infinity, alignment: .top)
    .focusSection()
    .defaultFocus(focus, defaultTarget, priority: .userInitiated)
    .padding(.trailing, StillRow.margin)
  }

  private func panel(scrolls: Bool) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      if scrolls { ScrollView(showsIndicators: false) { places } } else { places }
      startButton
      if let apartLine {
        Text(apartLine)
          .typeStyle(.captionSmall)
          .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(24)
    .frame(width: TogetherLayout.listWidth(for: textSize), alignment: .topLeading)
    .frame(maxHeight: scrolls ? .infinity : nil, alignment: .top)
    .glassSurface(in: RoundedRectangle(cornerRadius: 30))
  }

  private var places: some View {
    let rows = plan.listed
    return VStack(alignment: .leading, spacing: 12) {
      Text(TogetherWords.heading(chosen: plan.chosen.count))
        .typeStyle(.callout)
        .foregroundStyle(Palette.coolWhite)
      Text(TogetherWords.line(chosen: plan.chosen.count, hasPair: !plan.pair.isEmpty))
        .typeStyle(.captionSmall)
        .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
        .padding(.bottom, 4)
      if let removedLine {
        Text(removedLine)
          .typeStyle(.captionSmall)
          .foregroundStyle(Palette.coolWhite)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.bottom, 4)
          .accessibilityIdentifier("removedLine")
      }
      ForEach(Array(rows.enumerated()), id: \.element.id) { index, video in
        TogetherRow(
          video: video, position: plan.chosen.isEmpty ? nil : index + 1, showsStill: !isLarge, focus: focus
        ) {
          onRemove(video)
        }
      }
      ForEach(0 ..< max(0, TogetherChoices.limit - rows.count), id: \.self) { _ in TogetherEmptyRow() }
    }
  }

  private var startButton: some View {
    Button(action: onStart) { Text("Start").typeStyle(.callout) }
      .buttonStyle(TogetherStartStyle())
      .disabled(!plan.canStart)
      .focused(focus, equals: TogetherLayout.startID)
      .accessibilityLabel(TogetherWords.startLabel(for: plan.start))
      .accessibilityHint(plan.canStart ? "" : TogetherWords.startHint(chosen: plan.chosen.count) ?? "")
      .accessibilityIdentifier(TogetherLayout.startID)
  }
}
