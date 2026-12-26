import Foundation

public enum GalleryRules {
  public static let rowLimit = 20

  public static func row(in catalog: Catalog, filters: VideoFilters, now: Date) -> [Video] {
    Array(VideoList.videos(in: catalog, filters: filters, now: now).prefix(rowLimit))
  }

  /// With exactly two live, Watch Live already opens both side by side, so Multiview is there only when `hasArrangement`
  /// says that it would open other pictures.
  public static func topLine(
    live: [Video], nextLaunch: TopLineContent.First?, hasVideos: Bool,
    hasArrangement: Bool = false
  ) -> TopLineContent {
    let first: TopLineContent.First? =
      if let newest = live.first {
        .watchLive(name: live.count == 1 ? newest.shortName : "\(live.count) broadcasts")
      } else {
        nextLaunch
      }
    return TopLineContent(first: first, hasMultiview: hasVideos && (live.count != 2 || hasArrangement), hasSearch: hasVideos)
  }

  public static func progress(of video: Video, placeSeconds: Double?) -> Double? {
    guard let place = watchedPlace(of: video, placeSeconds), let duration = video.durationSeconds else { return nil }
    return min(place / Double(duration), 1)
  }

  public static func timeLeft(of video: Video, placeSeconds: Double?) -> String? {
    remaining(of: video, placeSeconds).map { Length(seconds: $0).text + " left" }
  }

  public static func spokenTimeLeft(of video: Video, placeSeconds: Double?) -> String? {
    remaining(of: video, placeSeconds).map { Length(seconds: $0).spoken + " left" }
  }

  public static func started(_ date: Date, now: Date, calendar: Calendar) -> String {
    let clock = LaunchDateText.time(date, calendar: calendar)
    guard !calendar.isDate(date, inSameDayAs: now) else { return "Started \(clock)" }
    return "Started \(format(date, calendar: calendar) { $0.month(.abbreviated).day() }), \(clock)"
  }

  public static func caption(for video: Video, now: Date, calendar: Calendar) -> String {
    if video.isLive { return started(video.date, now: now, calendar: calendar) }
    let day = day(of: video, now: now, calendar: calendar)
    return video.kind == .postedVideo ? "Posted video, \(day)" : day
  }

  /// `when` replaces the day, for a still that names more than its day.
  public static func label(
    for video: Video, placeSeconds: Double?, now: Date, calendar: Calendar, when: String? = nil
  ) -> String {
    if video.isLive { return "\(video.title), live broadcast" }
    let day = day(of: video, now: now, calendar: calendar)
    let spokenDay = video.kind == .postedVideo ? "posted video, \(day)" : day
    let parts = [video.title, when ?? spokenDay, spokenTimeLeft(of: video, placeSeconds: placeSeconds)]
    return parts.compactMap(\.self).joined(separator: ", ")
  }

  public static func facts(for video: Video, placeSeconds: Double?, now: Date, calendar: Calendar) -> [String] {
    if video.isLive { return [started(video.date, now: now, calendar: calendar)] }
    let day = format(video.date, calendar: calendar) { $0.month(.wide).day().year() }
    let length = video.durationSeconds.flatMap { $0 > 0 ? Length(seconds: $0).text : nil }
    return [day, length, timeLeft(of: video, placeSeconds: placeSeconds)].compactMap(\.self)
  }

  private static func day(of video: Video, now: Date, calendar: Calendar) -> String {
    let isThisYear = calendar.isDate(video.date, equalTo: now, toGranularity: .year)
    return format(video.date, calendar: calendar) { isThisYear ? $0.month(.wide).day() : $0.month(.wide).day().year() }
  }

  private static func watchedPlace(of video: Video, _ placeSeconds: Double?) -> Double? {
    guard !video.isLive, let duration = video.durationSeconds, duration > 0,
          let place = placeSeconds, place.isFinite, place > 0
    else { return nil }
    return place
  }

  private static func remaining(of video: Video, _ placeSeconds: Double?) -> Int? {
    guard let place = watchedPlace(of: video, placeSeconds), let duration = video.durationSeconds else { return nil }
    let seconds = Int((Double(duration) - place).rounded())
    return seconds >= 1 ? seconds : nil
  }

  private static func format(
    _ date: Date, calendar: Calendar, _ style: (Date.FormatStyle) -> Date.FormatStyle
  ) -> String {
    date.formatted(
      style(
        Date.FormatStyle(
          locale: calendar.locale ?? Locale(identifier: "en_US"), calendar: calendar, timeZone: calendar.timeZone
        )
      )
    )
  }
}

private struct Length {
  let seconds: Int

  private var minutes: Int { (seconds + 30) / 60 }

  var text: String {
    if seconds < 60 { return "\(seconds) sec" }
    if minutes < 60 { return "\(minutes) min" }
    let rest = minutes % 60
    return rest == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(rest) min"
  }

  var spoken: String {
    if seconds < 60 { return Self.count(seconds, "second") }
    if minutes < 60 { return Self.count(minutes, "minute") }
    let hours = Self.count(minutes / 60, "hour")
    let rest = minutes % 60
    return rest == 0 ? hours : "\(hours) \(Self.count(rest, "minute"))"
  }

  private static func count(_ number: Int, _ unit: String) -> String {
    "\(number) \(unit)\(number == 1 ? "" : "s")"
  }
}
