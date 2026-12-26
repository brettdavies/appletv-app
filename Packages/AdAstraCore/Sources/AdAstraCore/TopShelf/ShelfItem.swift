import Foundation

public struct ShelfItem: Sendable, Equatable {
  public let identifier: String
  public let section: String
  public let contextTitle: String
  public let title: String
  public let imageURL: URL?
  public private(set) var expiration: Date?
  public let playLink: URL?
  public let moreInfoLink: URL
  /// What the full-screen style writes under the title; nil when there is nothing true to say.
  public let summary: String?
  public let creationDate: Date?
  /// Seconds; nil for anything that has no fixed length.
  public let duration: Double?
  /// An earlier launch's picture, for the full-screen style only: a card has nowhere to say whose it is.
  public internal(set) var borrowedImageURL: URL?
  /// Plays after the picture in the full-screen style.
  public internal(set) var clipURL: URL?

  /// What Select does on a card: play when it can, else the screen the card names.
  public var selectLink: URL { playLink ?? moreInfoLink }

  /// What the system draws, so two shelves compare equal when only their expiry times moved.
  public var withoutExpiry: ShelfItem {
    var item = self
    item.expiration = nil
    return item
  }
}
