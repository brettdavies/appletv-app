import AdAstraCore
import Foundation
import TVServices

enum ShelfItems {
  static func content(for items: [ShelfItem], style: ShelfStyle) -> (any TVTopShelfContent)? {
    guard !items.isEmpty else { return nil }
    switch style {
    case .cards: return sectioned(items)
    case .fullScreen: return TVTopShelfCarouselContent(style: .details, items: items.map(carouselItem(for:)))
    }
  }

  private static func sectioned(_ items: [ShelfItem]) -> TVTopShelfSectionedContent {
    let sections = ShelfSection.grouping(items).map { section in
      let collection = TVTopShelfItemCollection(items: section.items.map(card(for:)))
      collection.title = section.title
      return collection
    }
    return TVTopShelfSectionedContent(sections: sections)
  }

  private static func card(for item: ShelfItem) -> TVTopShelfSectionedItem {
    let card = TVTopShelfSectionedItem(identifier: item.identifier)
    card.title = item.title
    card.imageShape = .hdtv
    // No expirationDate: the system captions a focused card that has one "N minutes Left" in place of its title.
    card.playAction = item.playLink.map { TVTopShelfAction(url: $0) }
    card.displayAction = TVTopShelfAction(url: item.selectLink)
    setPicture(item.imageURL, on: card)
    return card
  }

  private static func carouselItem(for item: ShelfItem) -> TVTopShelfCarouselItem {
    let carousel = TVTopShelfCarouselItem(identifier: item.identifier)
    carousel.contextTitle = item.contextTitle
    carousel.title = item.title
    carousel.summary = item.summary
    carousel.creationDate = item.creationDate
    carousel.duration = item.duration ?? 0
    carousel.expirationDate = item.expiration
    carousel.playAction = item.playLink.map { TVTopShelfAction(url: $0) }
    carousel.displayAction = item.moreInfoLink == item.playLink ? nil : TVTopShelfAction(url: item.moreInfoLink)
    carousel.previewVideoURL = item.clipURL
    setPicture(item.imageURL ?? item.borrowedImageURL, on: carousel)
    return carousel
  }

  private static func setPicture(_ url: URL?, on shown: TVTopShelfItem) {
    let picture = url ?? Bundle.main.url(forResource: "ShelfPicture", withExtension: "png")
    shown.setImageURL(picture, for: .screenScale1x)
    shown.setImageURL(picture, for: .screenScale2x)
  }
}
