import Foundation

public enum YearOption: Sendable, Equatable, Hashable {
  case recent
  case allYears
  case year(Int)
}

public struct LaunchChoice: Sendable, Equatable {
  public var rocket: Rocket?
  public var site: LandingSite?
  public var year: YearOption?

  public init(rocket: Rocket? = nil, site: LandingSite? = nil, year: YearOption? = nil) {
    self.rocket = rocket
    self.site = site
    self.year = year
  }

  public var isNarrowing: Bool { rocket != nil || site != nil }

  /// No posted video has a rocket or a landing site, so showing them gives both up.
  public func showing(_ kinds: VideoFilters) -> LaunchChoice {
    kinds.showsVideos ? LaunchChoice(year: year) : self
  }
}

public struct LaunchPage: Sendable, Equatable {
  public let videos: [Video]
  public let count: Int
  public let countsLaunches: Bool
  public let rockets: [Rocket]
  public let sites: [LandingSite]
  public let years: [Int]
  public let offersRecent: Bool
  public let showsYearMenu: Bool
  public let choice: LaunchChoice
  public let window: YearOption
  public let groupsByYear: Bool
  /// The kinds of landing the Land Together page can show; empty for every other page.
  public let kinds: [LandingKind]
  /// The kind in use, or nil when the page is not Land Together's.
  public let kind: LandingKind?
  /// The kinds of video in use. A chosen rocket or landing site has only broadcasts, whatever the saved choice. Nil on
  /// the mode pages.
  public let videoKinds: VideoFilters?
  /// Shown only while there is a video of each kind.
  public let showsVideoKindsMenu: Bool
  let videoLine: String?

  public var restWindow: YearOption { offersRecent ? .recent : .allYears }

  /// Boosters are at rest, so the menu shows a check only for another kind.
  public var restKind: LandingKind? { kinds.first }

  /// Shown only while both kinds have a launch.
  public var showsKindMenu: Bool { kinds.count > 1 }

  /// All Videos' line beside the title: `countLabel`, or the broadcasts and posted videos the choice shows or hides.
  public var countLine: String { videoLine ?? countLabel }

  public var countLabel: String {
    if kind != nil { return "\(count) landing\(count == 1 ? "" : "s")" }
    let unit = countsLaunches ? "launch" : "video"
    return "\(count) \(unit)\(count == 1 ? "" : countsLaunches ? "es" : "s")"
  }
}
