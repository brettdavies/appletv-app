import Foundation

public enum TroubleButton: Sendable, Equatable {
  case tryAgain, showAll

  public var title: String {
    switch self {
    case .tryAgain: "Try Again"
    case .showAll: "Show All"
    }
  }
}

public struct TroubleNotice: Sendable, Equatable {
  public let title: String
  public let message: String?
  public let button: TroubleButton?
  public let afterFailedTry: String?

  public init(title: String, message: String?, button: TroubleButton?, afterFailedTry: String? = nil) {
    self.title = title
    self.message = message
    self.button = button
    self.afterFailedTry = afterFailedTry
  }
}

public enum TroubleRules {
  /// Offline outranks every empty-list message. A saved copy with trouble on the server looks as usual.
  public static func notice(for state: CatalogState, filters: VideoFilters, now: Date) -> TroubleNotice? {
    switch state {
    case .waiting:
      return nil
    case let .noConnection(saved):
      let words =
        saved == nil
          ? "Videos will appear when this Apple TV is back online."
          : "Videos will be ready to play when this Apple TV is back online."
      return TroubleNotice(
        title: "No Connection", message: words, button: .tryAgain, afterFailedTry: "Checked again. Still offline."
      )
    case .unavailable:
      return TroubleNotice(
        title: "Videos aren't available right now.", message: nil, button: .tryAgain,
        afterFailedTry: "Checked again. Still unavailable."
      )
    case let .ready(catalog, _):
      return emptyNotice(in: catalog, filters: filters, now: now)
    }
  }

  public static func dimsStills(in state: CatalogState) -> Bool {
    if case .noConnection(.some) = state { true } else { false }
  }

  public static func tabLine(catalog: Catalog?, filters: VideoFilters, now: Date) -> String {
    catalog.flatMap { hiddenWords(in: $0, filters: filters, now: now) } ?? nothingYet
  }

  /// One sentence for a choice that hides every video there is. Nil when something shows or nothing exists.
  public static func hiddenWords(shown: [Video], all: [Video], filters: VideoFilters) -> String? {
    guard shown.isEmpty, !all.isEmpty else { return nil }
    return filters.showsBroadcasts ? "Posted videos are off in All Videos." : "Broadcasts are off in All Videos."
  }

  public static func hiddenWords(in catalog: Catalog, filters: VideoFilters, now: Date) -> String? {
    hiddenWords(
      shown: VideoList.videos(in: catalog, filters: filters, now: now),
      all: VideoList.videos(in: catalog, filters: VideoFilters(), now: now), filters: filters
    )
  }

  private static let nothingYet = "Nothing to show yet."

  private static func emptyNotice(in catalog: Catalog, filters: VideoFilters, now: Date) -> TroubleNotice? {
    guard VideoList.videos(in: catalog, filters: filters, now: now).isEmpty else { return nil }
    guard let words = hiddenWords(in: catalog, filters: filters, now: now) else {
      return TroubleNotice(
        title: "No Videos Yet", message: "The list is empty right now. Try again in a few minutes.", button: .tryAgain,
        afterFailedTry: "Checked again. Still empty."
      )
    }
    return TroubleNotice(title: "Nothing to Show", message: words, button: .showAll)
  }
}
