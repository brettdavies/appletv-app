import AdAstraCore

enum Origin: Equatable {
  case gallery, allVideos, launchTogether, multiview, search, countdown(String), leftOpen
}

enum Screen {
  case opening
  case trouble
  case gallery(focus: GalleryFocus?)
  case player(PlayerModel, origin: Origin)
  case multiview(MultiviewStart)
  case countdown(launchID: String)
  case settings
  case allVideos(focus: String?)
  case launchTogether
  case search(focus: String?)

  var isTrouble: Bool {
    if case .trouble = self { true } else { false }
  }

  var endsSearch: Bool {
    switch self {
    case .gallery, .allVideos: true
    default: false
    }
  }

  var name: String {
    switch self {
    case .opening: "opening"
    case .trouble: "trouble"
    case .gallery: "gallery"
    case .player: "player"
    case .multiview: "multiview"
    case .countdown: "countdown"
    case .settings: "settings"
    case .allVideos: "allVideos"
    case .launchTogether: "launchTogether"
    case .search: "search"
    }
  }
}

extension CatalogState {
  var catalog: Catalog? {
    switch self {
    case let .ready(catalog, _): catalog
    case let .noConnection(saved): saved
    case .waiting, .unavailable: nil
    }
  }
}
