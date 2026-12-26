import Foundation

enum VideoCountLine {
  /// Plain words for the page at rest. With no posted video anywhere, nothing is said about them.
  static func make(videos: [Video], filters: VideoFilters, hasPostedVideos: Bool, isRecent: Bool) -> String {
    let count = videos.count
    let kind = { (word: String) in noun(count, isRecent ? "recent \(word)" : word) }
    guard hasPostedVideos else { return kind("broadcast") }
    if filters.showsBroadcasts, filters.showsVideos { return kind("video") }
    if filters.showsBroadcasts { return kind("broadcast") }
    return kind(videos.contains(where: \.isLive) ? "video" : "posted video")
  }

  private static func noun(_ count: Int, _ word: String) -> String {
    "\(count) \(word)\(count == 1 ? "" : "s")"
  }
}
