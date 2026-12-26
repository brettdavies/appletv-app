import Foundation

public struct TileDescription: Sendable, Equatable {
  public var title: String
  public var isLive: Bool
  public var behind: String?
  public var headsUp: String?
  public var phase: TilePhase
  public var hasSound: Bool
  public var position: Int
  public var count: Int

  public init(
    title: String, isLive: Bool, behind: String?, headsUp: String?, phase: TilePhase, hasSound: Bool,
    position: Int, count: Int
  ) {
    self.title = title
    self.isLive = isLive
    self.behind = behind
    self.headsUp = headsUp
    self.phase = phase
    self.hasSound = hasSound
    self.position = position
    self.count = count
  }
}

public enum PressDirection: String, Sendable {
  case up = "Up", down = "Down"
}

public enum TileWords {
  public static func status(_ phase: TilePhase) -> String? {
    switch phase {
    case .opening, .playing: nil
    case .reconnecting: "Reconnecting"
    case .ended: "Ended"
    case .cannotPlay: "This Video Can't Play"
    }
  }

  public static func spoken(_ tile: TileDescription) -> String {
    var parts = [LaunchWords.spoken(tile.title)]
    if tile.isLive { parts.append(tile.behind == nil ? "live" : "live broadcast") }
    parts.append(contentsOf: [tile.behind, tile.headsUp.map(LaunchWords.spoken), status(tile.phase)].compactMap(\.self))
    if tile.hasSound { parts.append("sound on") }
    parts.append("\(tile.position) of \(tile.count)")
    return parts.joined(separator: ", ")
  }

  public static func opened(liveCount: Int, soundTitle: String) -> String {
    "\(liveCount) broadcasts are live. Sound is on \(soundTitle)."
  }

  public static func dropped(_ title: String) -> String { "\(title) stopped. Reconnecting." }

  public static func back(_ title: String) -> String { "\(title) is back." }

  public static func ended(_ title: String, soundMovedTo other: String?) -> String {
    other.map { "\(title) has ended. Sound moved to \($0)." } ?? "\(title) has ended."
  }

  public static func cannotPlay(_ title: String) -> String { "\(title) can't play." }

  public static func moreLive(_ count: Int, press: PressDirection = .down) -> String {
    count == 1
      ? "1 more broadcast is live. Press \(press.rawValue) to see it."
      : "\(count) more broadcasts are live. Press \(press.rawValue) to see them."
  }

  public static func isLive(_ title: String) -> String { "\(title) is live." }

  public static func liveLine(_ title: String, canAdd: Bool, press: PressDirection = .down) -> String {
    "\(isLive(title)) Press \(press.rawValue) to \(canAdd ? "add" : "see") it."
  }

  /// A heads-up for a line with no room for all of it.
  public static func short(_ headsUp: String) -> String {
    headsUp.replacingOccurrences(of: " in about ", with: " in ")
  }

  public static func controlsFor(_ title: String) -> String { "Controls are for \(title)." }

  public static func progress(position: Double, duration: Double?) -> String? {
    guard let duration, duration > 0, duration.isFinite, position.isFinite else { return nil }
    return "\(clock(min(max(position, 0), duration))) of \(clock(duration))"
  }

  private static func clock(_ seconds: Double) -> String {
    let whole = Int(seconds)
    let (hours, minutes, rest) = (whole / 3600, whole % 3600 / 60, whole % 60)
    return hours > 0
      ? "\(hours):\(String(format: "%02d", minutes)):\(String(format: "%02d", rest))"
      : "\(minutes):\(String(format: "%02d", rest))"
  }
}
