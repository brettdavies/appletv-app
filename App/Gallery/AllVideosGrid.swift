import AdAstraCore
import SwiftUI

struct AllVideosGrid: View {
  static let cellWidth: CGFloat = 410
  static let spacing: CGFloat = 40

  let groups: [MonthGroup]
  let isDimmed: Bool
  let now: Date
  let calendar: Calendar
  let places: SavedPlaces?
  let returnTarget: String?
  let focus: FocusState<String?>.Binding
  let onAppearing: (String) -> Void
  let onSelect: (Video) -> Void
  var columnCount: Int?
  var chosenPosition: (String) -> Int? = { _ in nil }
  var fadesUnchosen = false
  var landing: (Video) -> StillRowItem.Landing? = { _ in nil }

  @Environment(\.dynamicTypeSize) private var textSize

  static func columnCount(for size: DynamicTypeSize) -> Int { size.isAccessibilitySize ? 3 : 4 }

  private var columns: [GridItem] {
    Array(
      repeating: GridItem(.fixed(Self.cellWidth), spacing: Self.spacing, alignment: .topLeading),
      count: columnCount ?? Self.columnCount(for: textSize)
    )
  }

  var body: some View {
    LazyVGrid(columns: columns, alignment: .leading, spacing: 36) {
      ForEach(groups) { group in
        Section {
          ForEach(group.videos) { cell($0) }
        } header: {
          Text(group.title)
            .typeStyle(.headline)
            .foregroundStyle(Palette.coolWhite)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("month-\(group.id)")
        }
      }
    }
    .scrollTargetLayout()
    .focusSection()
    .defaultFocus(focus, returnTarget, priority: .userInitiated)
  }

  private func cell(_ video: Video) -> some View {
    let position = chosenPosition(video.id)
    return StillRowButton(
      item: StillRowItem(
        video: video, placeSeconds: places?.place(for: video.id), now: now, calendar: calendar,
        chosenPosition: position, landing: landing(video)
      ),
      width: Self.cellWidth, isDimmed: isDimmed, looksDimmed: fadesUnchosen && position == nil
    ) {
      onSelect(video)
    }
    .focused(focus, equals: video.id)
    .id(video.id)
    .onAppear { onAppearing(video.id) }
  }
}
