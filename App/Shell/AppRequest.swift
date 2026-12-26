import AdAstraCore

struct WatchOptions: Sendable {
  var showsOffer = true
  var soundRise: Double = 0
  var startAt: Double?
  var savesPlace = true
  var isOverSplit = false
  var isRetry = false
  var address = StreamAddress()
}

enum GalleryFocus: Sendable, Equatable {
  case video(String), nextLaunch, multiview, addedLive, settings, search, allVideos, launchTogether, landTogether
}

enum AppAlert: Sendable {
  case couldNotReconnect(Video), cannotPlay(Video), mayBeGone(Video), hasEnded(Video), linkIsGone(DeepLink)
}

enum MultiviewStart: Sendable {
  case live(soundOn: String?), with(Video), together([Video], TogetherMode)
}

enum AppRequest: Sendable {
  case watch(Video, WatchOptions)
  case leavePlayer(alert: AppAlert?)
  case gallery(focus: GalleryFocus?)
  case multiview(MultiviewStart)
  case countdown(launchID: String)
  case settings, search, allVideos, launchTogether, landTogether
  case launchTogetherWith(Video)
  case landTogetherWith(Video, LandingKind)
}
