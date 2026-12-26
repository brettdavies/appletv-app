import Foundation

public struct MonthGroup: Sendable, Equatable, Identifiable {
  public let id: String
  public let title: String
  public let isLive: Bool
  public let videos: [Video]
}

public enum MonthGroups {
  public static let liveID = "live"
  public static let resultsID = "results"

  public static func single(title: String, videos: [Video]) -> MonthGroup {
    MonthGroup(id: resultsID, title: title, isLive: false, videos: videos)
  }

  /// `videos` arrive in `VideoList` order. Live ones form one group first and never join a month.
  public static func groups(from videos: [Video], calendar: Calendar, byYear: Bool = false) -> [MonthGroup] {
    var result: [MonthGroup] = []
    let live = videos.filter(\.isLive)
    if !live.isEmpty { result.append(MonthGroup(id: liveID, title: "Live", isLive: true, videos: live)) }
    var months: [String: [Video]] = [:]
    var order: [(id: String, date: Date)] = []
    for video in videos where !video.isLive {
      let id = groupID(of: video.date, calendar: calendar, byYear: byYear)
      if months[id] == nil { order.append((id, video.date)) }
      months[id, default: []].append(video)
    }
    for (id, date) in order {
      result.append(
        MonthGroup(id: id, title: title(of: date, calendar: calendar, byYear: byYear), isLive: false, videos: months[id] ?? [])
      )
    }
    return result
  }

  /// The last video of the next row when that row is too short to have one directly below, where focus finds nothing.
  public static func nearestBelow(_ id: String, in groups: [MonthGroup], columns: Int) -> String? {
    let rows = groups.flatMap { group in
      stride(from: 0, to: group.videos.count, by: columns).map { Array(group.videos[$0...].prefix(columns)) }
    }
    guard let row = rows.firstIndex(where: { $0.contains { $0.id == id } }), rows.indices.contains(row + 1),
          let column = rows[row].firstIndex(where: { $0.id == id }), rows[row + 1].count <= column
    else { return nil }
    return rows[row + 1].last?.id
  }

  private static func groupID(of date: Date, calendar: Calendar, byYear: Bool) -> String {
    let parts = calendar.dateComponents([.year, .month], from: date)
    if byYear { return String(format: "%04d", parts.year ?? 0) }
    return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
  }

  private static func title(of date: Date, calendar: Calendar, byYear: Bool) -> String {
    let style = Date.FormatStyle(
      locale: calendar.locale ?? Locale(identifier: "en_US"), calendar: calendar, timeZone: calendar.timeZone
    )
    return date.formatted(byYear ? style.year() : style.month(.wide).year())
  }
}
