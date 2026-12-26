import Foundation

/// Declaration order is the order on screen.
public enum ControlButton: String, Sendable, Hashable, CaseIterable {
  /// Opens a broadcast that isn't one of the pictures, where `watchLive` catches a picture up with its own.
  case watchBroadcast
  case launchTogether, landTogether, liftoff, landing, nextMoment, tryAgain, watchLive, watchFromStart, playFromStart, makeLarge, remove

  public var title: String {
    switch self {
    case .launchTogether: "Launch Together"
    case .landTogether: "Land Together"
    case .liftoff: "Liftoff"
    case .landing: "Landing"
    case .nextMoment: "Next Moment"
    case .tryAgain: "Try Again"
    case .watchBroadcast, .watchLive: "Watch Live"
    case .watchFromStart: "Watch from Start"
    case .playFromStart: "Play from Start"
    case .makeLarge: "Make Large"
    case .remove: "Remove"
    }
  }

  public var actsOnPicture: Bool {
    switch self {
    case .tryAgain, .watchLive, .watchFromStart, .playFromStart, .makeLarge: true
    case .remove, .watchBroadcast, .launchTogether, .landTogether, .liftoff, .landing, .nextMoment: false
    }
  }
}

public enum SoundPicture: Sendable, Equatable {
  case live, behind, recording, reconnecting, ended(canPlayFromStart: Bool), cannotPlay, addressClosed

  public var isOver: Bool {
    switch self {
    case .ended, .cannotPlay, .addressClosed: true
    case .live, .behind, .recording, .reconnecting: false
    }
  }
}

public enum TogetherControls: Sendable, Equatable {
  case unavailable, offered
  case on(hasNextMoment: Bool, mode: TogetherMode = .launch)
}

public enum ControlTarget: Sendable, Equatable {
  case button(ControlButton), row
}

public enum ControlRules {
  public static let closeSeconds: Double = 15
  public static let lateSelectSeconds: Double = 1
  public static let secondSelectSeconds: Double = 0.5
  public static let controlsHint = "Controls"
  public static let fullScreenHint = "Full Screen"
  public static let doneHint = "Done"
  public static let multiviewHint = "Multiview"
  public static let opensFullScreen = "Opens full screen."
  public static let pressDownForControls = "Press down for controls."
  public static let pressBackWhenDone = "Press Back when done."
  public static let chooseReplaced = "Choose the picture to replace."
  public static let replacesThis = "Replaces this picture."
  public static let pressBackForMultiview = "Press Back for Multiview."
  public static let lineSeconds: Double = 15
  public static let rowLimit = GalleryRules.rowLimit

  /// What Select does on a picture, and so whether "Full Screen" may show: with the controls open it goes to the
  /// controls, unless the one picture is all there is.
  public static func selectOpensFullScreen(_ phase: TilePhase, controlsOpen: Bool, pictures: Int) -> Bool {
    phase.canGoFullScreen && (!controlsOpen || pictures == 1)
  }

  public static func tileHint(opensFullScreen: Bool, opensControlsOnDown: Bool, isChoosing: Bool = false) -> String {
    if isChoosing { return replacesThis }
    return [opensFullScreen ? Self.opensFullScreen : nil, opensControlsOnDown ? pressDownForControls : nil]
      .compactMap(\.self).joined(separator: " ")
  }

  public static func buttons(
    for picture: SoundPicture, at index: Int, of count: Int, together: TogetherControls = .unavailable,
    canLaunch: Bool = false, canLand: Bool = false, hasBroadcast: Bool = false
  ) -> [ControlButton] {
    var offered: Set<ControlButton> = []
    if count == 3, index != 0 { offered.insert(.makeLarge) }
    if case let .on(hasNextMoment, mode) = together {
      offered.formUnion([.remove, mode == .launch ? .liftoff : .landing])
      if mode == .launch, canLand { offered.insert(.landTogether) }
      if mode != .launch, canLaunch { offered.insert(.launchTogether) }
      if hasBroadcast { offered.insert(.watchBroadcast) }
      if hasNextMoment { offered.insert(.nextMoment) }
      if picture == .cannotPlay { offered.insert(.tryAgain) }
    } else {
      if count > 1 { offered.insert(.remove) }
      if together == .offered { offered.insert(.launchTogether) }
      if together == .offered, canLand { offered.insert(.landTogether) }
      offered.formUnion(ownButtons(of: picture))
    }
    return ControlButton.allCases.filter(offered.contains)
  }

  private static func ownButtons(of picture: SoundPicture) -> Set<ControlButton> {
    switch picture {
    case .live: [.watchFromStart]
    case .behind: [.watchLive, .watchFromStart]
    case .recording: [.playFromStart]
    case let .ended(canPlayFromStart): canPlayFromStart ? [.playFromStart] : []
    case .cannotPlay: [.tryAgain]
    case .reconnecting, .addressClosed: []
    }
  }

  public static func replaces(_ picture: SoundPicture, ofPictures count: Int) -> Bool {
    count >= TileLayout.maxPictures || picture.isOver
  }

  public static func heading(replacing title: String?, isFull: Bool = false) -> String {
    title.map { "Replace \($0)" } ?? (isFull ? "Replace a Picture" : "Add Video")
  }

  public static func targetAfterPress(on buttons: [ControlButton]) -> ControlTarget {
    buttons.first(where: \.actsOnPicture).map(ControlTarget.button) ?? .row
  }

  public static func firstFocus(rowIsEmpty: Bool, buttons: [ControlButton]) -> ControlTarget? {
    if !rowIsEmpty { return .row }
    let keepsMode = buttons.first { $0 == .liftoff || $0 == .landing } ?? buttons.first { $0 != .remove }
    return keepsMode.map(ControlTarget.button)
  }

  public static func newest(_ videos: [Video]) -> Video? {
    videos.min { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
  }

  public static func row(in catalog: Catalog, filters: VideoFilters, showing: [String], lead: String?, now: Date) -> [Video] {
    var videos = VideoList.videos(in: catalog, filters: filters, now: now).filter { !showing.contains($0.id) }
    if let lead, let at = videos.firstIndex(where: { $0.id == lead }) {
      videos.insert(videos.remove(at: at), at: 0)
    }
    return Array(videos.prefix(rowLimit))
  }
}
