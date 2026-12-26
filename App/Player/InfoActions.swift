enum InfoActions {
  static let limit = 2

  static func order(isLive: Bool) -> [InfoAction] {
    isLive
      ? [.watchLive, .catchUp, .stopShortVersion, .fromStart]
      : [.watchLive, .shortVersion, .stopShortVersion, .fromStart]
  }

  static func picked(from offered: some Collection<InfoAction>, isLive: Bool) -> [InfoAction] {
    let offered = Set(offered)
    return Array(order(isLive: isLive).filter(offered.contains).prefix(limit))
  }

  static func title(for action: InfoAction, isLive: Bool = false) -> String {
    switch action {
    case .watchLive: "Watch Live"
    case .catchUp: "Catch Up"
    case .shortVersion: "Short Version"
    case .stopShortVersion: isLive ? "Stop Catch Up" : "Stop Short Version"
    case .fromStart: "Watch from Start"
    }
  }
}
