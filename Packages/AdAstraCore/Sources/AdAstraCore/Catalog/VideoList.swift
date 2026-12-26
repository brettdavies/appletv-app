import Foundation

public struct VideoFilters: Sendable, Hashable {
  public var showsBroadcasts: Bool
  public var showsVideos: Bool

  public init(showsBroadcasts: Bool = true, showsVideos: Bool = true) {
    self.showsBroadcasts = showsBroadcasts
    self.showsVideos = showsVideos
  }

  /// What a new install shows. `Preferences` falls back to this when the viewer has stored no choice.
  public static let firstChoice = VideoFilters(showsBroadcasts: true, showsVideos: false)

  /// What the menu on All Videos offers, in this order.
  public static let choices = [
    firstChoice, VideoFilters(), VideoFilters(showsBroadcasts: false, showsVideos: true),
  ]

  /// No choice turns everything off, so a pair with both off reads as Broadcasts.
  public var normalized: VideoFilters { showsBroadcasts || showsVideos ? self : .firstChoice }

  public var title: String {
    switch (normalized.showsBroadcasts, normalized.showsVideos) {
    case (true, true): "Broadcasts and Posted Videos"
    case (false, true): "Posted Videos"
    default: "Broadcasts"
    }
  }
}

public enum VideoList {
  public static let liveEntryLifetime: Double = 600

  public static func videos(in catalog: Catalog, filters: VideoFilters, now: Date) -> [Video] {
    let liveIsTrusted = StampFreshness.isFresh(catalog.generatedAt, within: liveEntryLifetime, now: now)
    let shown = catalog.videos.filter { video in
      switch video.state {
      case .live: liveIsTrusted
      case .upcoming: false
      case .ended where video.streamURL == nil: false
      default: video.kind == .postedVideo ? filters.showsVideos : filters.showsBroadcasts
      }
    }
    return shown.sorted { lhs, rhs in
      if lhs.isLive != rhs.isLive { return lhs.isLive }
      if lhs.date != rhs.date { return lhs.date > rhs.date }
      return lhs.id < rhs.id
    }
  }
}
