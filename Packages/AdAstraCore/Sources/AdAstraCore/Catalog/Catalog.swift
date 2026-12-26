import Foundation

public enum VideoKind: String, Sendable, Equatable, Hashable {
  case broadcast
  case postedVideo = "posted-video"
}

public enum BroadcastState: String, Sendable, Equatable, Hashable {
  case upcoming, live, ended
}

public enum PlannedPrecision: String, Sendable, Equatable, Hashable {
  case minute, day
}

public struct VideoImages: Sendable, Equatable, Hashable {
  public var wide: URL?
  public var small: URL?

  public init(wide: URL? = nil, small: URL? = nil) {
    self.wide = wide
    self.small = small
  }

  public var wideOrSmall: URL? { wide ?? small }
  public var smallOrWide: URL? { small ?? wide }
}

public struct Video: Sendable, Equatable, Hashable, Identifiable {
  public var id: String
  public var kind: VideoKind
  public var title: String
  public var shortTitle: String?
  public var description: String
  public var date: Date
  public var state: BroadcastState?
  public var streamURL: URL?
  public var durationSeconds: Int?
  public var launchID: String?
  public var images: VideoImages
  public var momentsURL: URL?
  public var captionedStreamURL: URL?

  public init(
    id: String,
    kind: VideoKind,
    title: String,
    shortTitle: String? = nil,
    description: String,
    date: Date,
    state: BroadcastState? = nil,
    streamURL: URL? = nil,
    durationSeconds: Int? = nil,
    launchID: String? = nil,
    images: VideoImages = VideoImages(),
    momentsURL: URL? = nil,
    captionedStreamURL: URL? = nil
  ) {
    self.id = id
    self.kind = kind
    self.title = title
    self.shortTitle = shortTitle
    self.description = description
    self.date = date
    self.state = state
    self.streamURL = streamURL
    self.durationSeconds = durationSeconds
    self.launchID = launchID
    self.images = images
    self.momentsURL = momentsURL
    self.captionedStreamURL = captionedStreamURL
  }

  public var shortName: String { shortTitle ?? title }
  public var isLive: Bool { state == .live }

  public var playbackURLs: [URL] {
    [captionedStreamURL, streamURL].compactMap(\.self)
  }
}

public enum Rocket: String, Sendable, Equatable, Hashable, CaseIterable {
  case falcon9 = "falcon-9"
  case falconHeavy = "falcon-heavy"
  case starship
}

public enum LandingSite: String, Sendable, Equatable, Hashable, CaseIterable {
  case droneShip = "drone-ship"
  case land
  case tower
}

public struct LaunchEntry: Sendable, Equatable, Hashable, Identifiable {
  public var id: String
  public var title: String
  public var shortTitle: String?
  public var url: URL?
  public var plannedLiftoffAt: Date?
  public var plannedPrecision: PlannedPrecision?
  public var rocket: Rocket?
  public var landingSite: LandingSite?
  public var landings: [String]
  public var isLiftoffSignedOff: Bool
  /// A silent clip whose clock follows the time left. The server decides at each play whether it may count.
  public var countdownClipURL: URL?

  public init(
    id: String,
    title: String,
    shortTitle: String? = nil,
    url: URL? = nil,
    plannedLiftoffAt: Date? = nil,
    plannedPrecision: PlannedPrecision? = nil,
    rocket: Rocket? = nil,
    landingSite: LandingSite? = nil,
    landings: [String] = [],
    isLiftoffSignedOff: Bool = false,
    countdownClipURL: URL? = nil
  ) {
    self.id = id
    self.title = title
    self.shortTitle = shortTitle
    self.url = url
    self.plannedLiftoffAt = plannedLiftoffAt
    self.plannedPrecision = plannedPrecision
    self.rocket = rocket
    self.landingSite = landingSite
    self.landings = landings
    self.isLiftoffSignedOff = isLiftoffSignedOff
    self.countdownClipURL = countdownClipURL
  }
}

public struct Catalog: Sendable, Equatable {
  public var generatedAt: Date
  public var refreshSeconds: Int
  public var videos: [Video]
  public var launches: [LaunchEntry]
  public var history: URL?

  public init(
    generatedAt: Date, refreshSeconds: Int, videos: [Video], launches: [LaunchEntry], history: URL? = nil
  ) {
    self.generatedAt = generatedAt
    self.refreshSeconds = refreshSeconds
    self.videos = videos
    self.launches = launches
    self.history = history
  }

  public func launchFileURL(of video: Video) -> URL? {
    guard let id = video.launchID else { return nil }
    return launches.first { $0.id == id }?.url
  }
}
