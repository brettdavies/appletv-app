import Foundation

public enum SessionAddition: Sendable, Equatable {
  case filled, replaced(String), none
}

public extension MultiviewSession {
  @discardableResult
  mutating func add(_ video: Video, replacing id: String? = nil) -> SessionAddition {
    guard index(of: video.id) == nil else { return .none }
    let target = id ?? soundID ?? videos.first?.id
    guard id != nil || videos.count >= TileLayout.maxPictures || soundIsOver, let target, let at = index(of: target) else {
      videos.append(video)
      return .filled
    }
    let takesSound = soundID == nil || soundID == target
    forget(target)
    videos[at] = video
    if takesSound { sound.hear(video.id) }
    return .replaced(target)
  }

  mutating func remove(_ id: String) {
    guard let at = index(of: id) else { return }
    videos.remove(at: at)
    forget(id)
    if soundID == nil { settleSound() }
  }

  mutating func makeLarge(_ id: String) {
    guard let at = index(of: id), at > 0 else { return }
    videos.swapAt(0, at)
  }

  mutating func reopen(_ id: String) {
    finished.remove(id)
  }

  mutating func replace(_ id: String, with video: Video) {
    guard let at = index(of: id) else { return }
    videos[at] = video
    finished.remove(id)
  }

  mutating func update(live: [Video]) {
    liveVideos = Self.newestFirst(live)
  }

  /// The same pictures as `catalog` has them, to be opened again. One that has ended or left the list drops out; with
  /// fewer than two left there is no arrangement.
  func restored(live: [Video], in catalog: Catalog) -> MultiviewSession? {
    var next = MultiviewSession(live: live)
    next.videos = videos.compactMap { video in
      guard !finished.contains(video.id) else { return nil }
      return video.isLive ? live.first { $0.id == video.id } : catalog.videos.first { $0.id == video.id }
    }
    guard next.videos.count > 1 else { return nil }
    next.sound = sound
    for video in videos where next.index(of: video.id) == nil { next.sound.remove(video.id) }
    if next.soundID == nil { next.settleSound() }
    return next
  }
}

extension MultiviewSession {
  static func newestFirst(_ videos: [Video]) -> [Video] {
    videos.sorted { $0.date != $1.date ? $0.date > $1.date : $0.id < $1.id }
  }

  mutating func forget(_ id: String) {
    finished.remove(id)
    sound.remove(id)
  }

  mutating func settleSound() {
    guard let next = videos.first(where: { !finished.contains($0.id) }) ?? videos.first else { return }
    sound.hear(next.id)
  }
}
