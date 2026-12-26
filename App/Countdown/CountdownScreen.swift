import AdAstraCore
import SwiftUI

struct CountdownScreen: View {
  let model: AppModel
  let launchID: String

  var body: some View {
    CountdownContent(model: model, launchID: launchID)
      .id(launchID)
  }
}

private enum Field {
  case gallery
}

private struct CountdownContent: View {
  let model: AppModel
  @State private var countdown: CountdownModel
  @State private var shownPicture: Video?
  @FocusState private var focus: Field?
  @Environment(\.dynamicTypeSize) private var textSize
  private let assistive = AssistiveState.shared

  init(model: AppModel, launchID: String) {
    self.model = model
    _countdown = State(
      initialValue: CountdownModel(
        launchID: launchID, model: model, holdsTimers: { AssistiveState.shared.holdsTimers }
      )
    )
  }

  var body: some View {
    ZStack {
      CountdownPicture(
        video: countdown.picture, look: .countdown, isHidden: countdown.isResting, shown: $shownPicture
      )
      if countdown.isResting {
        RestingClock(
          title: countdown.title, words: countdown.words, liveLine: liveLine, spot: countdown.spot,
          onWake: countdown.wakeFromRest, onLeave: leave
        )
      } else {
        VStack(spacing: 0) {
          if hasNotice || !textSize.isAccessibilitySize { notice }
          awake
        }
      }
    }
    .defaultFocus($focus, .gallery)
    .onExitCommand(perform: leave)
    .background(PressObserver { countdown.pressedWhileAwake() })
    .task { countdown.start() }
    .onDisappear { countdown.stop() }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("countdown")
  }

  private var liveLine: String? {
    countdown.liveElsewhere.first.map { "\($0.shortName) is live." }
  }

  private var hasNotice: Bool { !countdown.liveElsewhere.isEmpty }

  /// The largest text has room for the line or the notice, not both.
  private var plainLine: String? {
    hasNotice && textSize.isAccessibilitySize ? nil : countdown.plainLine
  }

  private static let noticeBandHeight: CGFloat = 240

  private var notice: some View {
    HStack {
      Spacer(minLength: 0)
      if hasNotice {
        WatchLiveNotice(live: countdown.liveElsewhere, showsWords: countdown.notice.isShowing, model: model)
      }
    }
    .padding(.horizontal, StillRow.margin)
    .frame(height: Self.noticeBandHeight, alignment: .top)
    .ignoresSafeArea(.container, edges: .horizontal)
    .focusSection()
  }

  private var awake: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        Text(countdown.title)
          .typeStyle(.title3)
          .lineLimit(2)
          .foregroundStyle(Palette.coolWhite)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("countdownName")
        if let line = plainLine {
          Text(line)
            .typeStyle(.callout)
            .lineLimit(2)
            .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
            .padding(.top, 8)
            .padding(.bottom, 24)
            .accessibilityIdentifier("countdownPlainLine")
        }
        CountdownClock(words: countdown.words, isResting: false)
        ForEach(countdown.promises, id: \.self) { line in
          Text(line)
            .typeStyle(.callout)
            .foregroundStyle(Palette.text(.supporting, increaseContrast: assistive.increaseContrast))
            .accessibilityIdentifier("countdownPromise")
        }
        if let picture = shownPicture ?? countdown.picture, let line = countdown.pictureLine(for: picture) {
          Text(line)
            .typeStyle(.captionSmall)
            .foregroundStyle(Palette.text(.unheard, increaseContrast: assistive.increaseContrast))
            .opacity(shownPicture == nil ? 0 : 1)
            .padding(.top, 16)
            .accessibilityIdentifier("countdownPictureLine")
        }
        Button("Go to Gallery", action: leave)
          .buttonStyle(.capsuleGlass)
          .focused($focus, equals: .gallery)
          .padding(.top, 40)
          .accessibilityIdentifier("goToGallery")
      }
      .frame(maxWidth: 1300, alignment: .leading)
      .padding(.top, 320 - Self.noticeBandHeight)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
    .focusSection()
  }

  private func leave() {
    model.handle(.gallery(focus: .nextLaunch))
  }
}
