import AdAstraCore
import SwiftUI

struct RootView: View {
  let model: AppModel
  @Environment(\.scenePhase) private var scenePhase

  var body: some View {
    ZStack {
      Palette.nearBlack.ignoresSafeArea()
      content
    }
    .background(PressObserver(countsFocusMoves: true) { model.pressed() })
    .alert(
      model.alert?.title ?? "", isPresented: alertIsShown, presenting: model.alert,
      actions: { alert in actions(for: alert) },
      message: { alert in if let words = model.message(of: alert) { Text(words) } }
    )
    .onOpenURL { model.handle(url: $0) }
    .onChange(of: scenePhase) { _, phase in model.scenePhaseChanged(phase) }
    .onAppear { model.start() }
    #if DEBUG
    .overlay(alignment: .topLeading) { ShellReadout(model: model) }
    #endif
  }

  @ViewBuilder private var content: some View {
    switch model.screen {
    case .opening: OpeningView(time: model.services.time)
    case .trouble: TroubleView(model: model)
    case let .gallery(focus): GalleryScreen(model: model, focus: focus).id(model.screenNumber)
    case let .player(player, _):
      PlayerStage(
        player: player, still: model.openingStill, pictureShown: { model.openingStill != nil }, time: model.services.time
      )
    case .multiview: MultiviewScreen(model: model)
    case let .countdown(launchID): CountdownScreen(model: model, launchID: launchID)
    case .settings: SettingsScreen(model: model)
    case let .allVideos(focus): AllVideosScreen(model: model, focus: focus)
    case .launchTogether: TogetherScreen(model: model)
    case let .search(focus): SearchScreen(model: model, focus: focus)
    }
  }

  private var alertIsShown: Binding<Bool> {
    Binding(get: { model.alert != nil }, set: { if !$0 { model.dismissAlert() } })
  }

  @ViewBuilder private func actions(for alert: AppAlert) -> some View {
    if let next = model.next(after: alert) { Button(next.title) { model.handle(next.request) } }
    Button("OK", role: .cancel) {}
  }
}

private struct PlayerStage: View {
  static let fadeSeconds = 0.35

  let player: PlayerModel
  let still: Video?
  let pictureShown: @MainActor () -> Bool
  let time: any TimeSource

  var body: some View {
    ZStack {
      if still == nil {
        PlayerScreen(model: player)
          .id(ObjectIdentifier(player))
      }
      if let still {
        OpeningStill(video: still, time: time)
          .id(still.id)
          .transition(.opacity)
      }
    }
    .animation(.easeOut(duration: Self.fadeSeconds), value: still?.id)
    .background(BackGuard(player: player, pictureShown: pictureShown))
  }
}

#if DEBUG
private struct ShellReadout: View {
  let model: AppModel

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      DebugReadout(identifier: "shellState", value: "screens=\(model.history.joined(separator: ">")) players=\(StreamPlayer.openCount)")
    }
  }
}
#endif
