import Foundation

public enum ShelfPlan {
  public static let linkScheme = "adastratv"
  /// Cards in all, Launch Together included.
  public static let itemLimit = 6
  public static let titleLimit = 80
  public static let togetherNameLimit = 40
  public static let launchHorizon: Double = 365 * 86400

  static let sharedLimit = itemLimit - 1
  static let liveTitle = "Live Now"
  static let togetherTitle = "Launch Together"
  static let togetherSummary = "Two past launches, lined up so they lift off at the same instant."
  static let recentLaunchesTitle = "Recent Launches"
  static let recentVideosTitle = "Recent Videos"

  /// Live broadcasts, then the next launch, then Launch Together, then the most recent launches' broadcasts, and
  /// recordings of other kinds only when those run short. Live, next and recent cards share `sharedLimit` places; the
  /// one place kept for Launch Together stays empty without a pair. `clockOffset` is the server's time minus the
  /// device's: system code compares expiry with the device's clock.
  public static func items(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double = 0
  ) -> [ShelfItem] {
    let live = liveVideos(in: catalog, now: now)
    let expiry = catalog.generatedAt.addingTimeInterval(VideoList.liveEntryLifetime - clockOffset)
    let liveItems = live.compactMap {
      item(for: $0, prefix: "live", section: liveTitle, context: liveTitle, expiration: expiry)
    }
    let launch = liveItems.count < sharedLimit
      ? launchItem(
        in: catalog, now: now, calendar: calendar, clockOffset: clockOffset, skipping: Set(live.compactMap(\.launchID))
      ) : nil
    let slots = sharedLimit - liveItems.count - (launch == nil ? 0 : 1)
    let recent = recentVideos(in: catalog, slots: slots, skipping: launch?.id)
    let together = TogetherPair.newest(in: catalog).flatMap(togetherItem)
    return liveItems + [launch?.item, together].compactMap(\.self)
      + recent.launches.compactMap { recentItem($0, section: recentLaunchesTitle, calendar: calendar) }
      + recent.others.compactMap { recentItem($0, section: recentVideosTitle, calendar: calendar) }
  }

  /// A finished video that plays, by the same rule as `VideoList`.
  static func isRecording(_ video: Video) -> Bool {
    switch video.state {
    case .live, .upcoming: false
    case .ended: video.streamURL != nil
    case nil: true
    }
  }

  private static func liveVideos(in catalog: Catalog, now: Date) -> [Video] {
    guard StampFreshness.isFresh(catalog.generatedAt, within: VideoList.liveEntryLifetime, now: now) else { return [] }
    var newest = NewestVideos(limit: sharedLimit)
    for video in catalog.videos where video.isLive { newest.offer(video) }
    return newest.videos
  }

  private static func recentVideos(
    in catalog: Catalog, slots: Int, skipping launchID: String?
  ) -> (launches: [Video], others: [Video]) {
    guard slots > 0 else { return ([], []) }
    var launches = NewestVideos(limit: slots)
    var others = NewestVideos(limit: slots)
    for video in catalog.videos where isRecording(video) {
      if let launchID, video.launchID == launchID { continue }
      if video.kind == .broadcast, video.launchID != nil { launches.offer(video) } else { others.offer(video) }
    }
    return (launches.videos, Array(others.videos.prefix(slots - launches.videos.count)))
  }

  private static func recentItem(_ video: Video, section: String, calendar: Calendar) -> ShelfItem? {
    item(
      for: video, prefix: "video", section: section, context: LaunchDateText.day(video.date, calendar: calendar),
      expiration: nil
    )
  }

  private static func item(
    for video: Video, prefix: String, section: String, context: String, expiration: Date?
  ) -> ShelfItem? {
    guard let more = link("video", video.id), let play = link("play", video.id) else { return nil }
    return ShelfItem(
      identifier: "\(prefix)-\(video.id)", section: section, contextTitle: context,
      title: String(video.title.prefix(titleLimit)), imageURL: video.images.wide, expiration: expiration,
      playLink: play, moreInfoLink: more, summary: summary(of: video), creationDate: video.date,
      duration: isRecording(video) ? length(of: video) : nil
    )
  }

  private static func summary(of video: Video) -> String? {
    let text = video.description.trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : text
  }

  private static func length(of video: Video) -> Double? {
    video.durationSeconds.flatMap { $0 > 0 ? Double($0) : nil }
  }

  private static func togetherItem(_ pair: TogetherPair) -> ShelfItem? {
    guard let link = link("together", pair.first.id, pair.second.id) else { return nil }
    let names = [pair.firstLaunch, pair.secondLaunch].map { String(($0.shortTitle ?? $0.title).prefix(togetherNameLimit)) }
    return ShelfItem(
      identifier: "together-\(pair.first.id)-\(pair.second.id)", section: togetherTitle, contextTitle: togetherTitle,
      title: names.joined(separator: " and "), imageURL: pair.second.images.wide, expiration: nil, playLink: link,
      moreInfoLink: link, summary: togetherSummary, creationDate: nil, duration: nil
    )
  }

  private static func launchItem(
    in catalog: Catalog, now: Date, calendar: Calendar, clockOffset: Double, skipping liveLaunches: Set<String>
  ) -> (id: String, item: ShelfItem)? {
    var narrowed = catalog
    narrowed.launches = catalog.launches.filter { entry in
      !liveLaunches.contains(entry.id) && (entry.plannedLiftoffAt?.timeIntervalSince(now) ?? 0) <= launchHorizon
    }
    var next = NextLaunch()
    next.update(catalog: narrowed, file: nil, now: now, calendar: calendar)
    guard let id = next.launchID, let entry = narrowed.launches.first(where: { $0.id == id }),
          let planned = entry.plannedLiftoffAt, let more = link("countdown", id)
    else { return nil }
    let isDay = entry.plannedPrecision == .day
    let day = LaunchDateText.day(planned, calendar: calendar)
    let when = isDay ? day : "\(day), \(LaunchDateText.time(planned, calendar: calendar))"
    let end = isDay ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: planned)) : planned
    let broadcast = catalog.videos.filter { $0.launchID == id }.max { $0.date < $1.date }
    let heading = "Next Launch, \(when)"
    let picture = LaunchPicture.video(for: id, in: catalog)
    let borrowed = picture.flatMap { LaunchPicture.line(for: $0, launchID: id, now: now, calendar: calendar) }
    let about = [broadcast.flatMap(summary(of:)), borrowed].compactMap(\.self).joined(separator: "\n")
    var item = ShelfItem(
      identifier: "launch-\(id)", section: heading, contextTitle: heading, title: String(entry.title.prefix(titleLimit)),
      imageURL: borrowed == nil ? picture?.images.wideOrSmall : nil, expiration: (end ?? planned).addingTimeInterval(-clockOffset),
      playLink: nil, moreInfoLink: more, summary: about.isEmpty ? nil : about, creationDate: planned,
      duration: nil
    )
    item.borrowedImageURL = borrowed == nil ? nil : picture?.images.wideOrSmall
    item.clipURL = countsDown(next.state(now: now, calendar: calendar), in: catalog, now: now) ? entry.countdownClipURL : nil
    return (id, item)
  }

  /// Close to liftoff the app's clock needs the launch's own file, which the shelf doesn't read; the clip's server does.
  private static func countsDown(_ state: NextLaunch.State, in catalog: Catalog, now: Date) -> Bool {
    switch state {
    case .ticking, .comingUp: true
    case let .clockOld(planned):
      planned.timeIntervalSince(now) <= LaunchFile.countdownWindow
        && StampFreshness.isFresh(catalog.generatedAt, within: NextLaunch.manifestLifetime, now: now)
    default: false
    }
  }

  private static func link(_ host: String, _ ids: String...) -> URL? {
    var parts = URLComponents()
    parts.scheme = linkScheme
    parts.host = host
    parts.path = ids.map { "/" + $0 }.joined()
    return parts.url
  }
}

/// The newest few videos of a stream of them, kept in `VideoList`'s order without sorting the whole library.
struct NewestVideos {
  let limit: Int
  private(set) var videos: [Video] = []

  mutating func offer(_ video: Video) {
    let index = videos.firstIndex { Self.isNewer(video, than: $0) } ?? videos.count
    guard index < limit else { return }
    videos.insert(video, at: index)
    if videos.count > limit { videos.removeLast() }
  }

  static func isNewer(_ lhs: Video, than rhs: Video) -> Bool {
    lhs.date != rhs.date ? lhs.date > rhs.date : lhs.id < rhs.id
  }
}
