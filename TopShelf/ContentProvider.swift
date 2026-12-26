import AdAstraCore
import Foundation
import TVServices

final class ContentProvider: TVTopShelfContentProvider {
  override func loadTopShelfContent(completionHandler: @escaping ((any TVTopShelfContent)?) -> Void) {
    nonisolated(unsafe) let done = completionHandler
    let style = ShelfStyle.read(from: ShelfStyle.sharedDefaults())
    Task {
      let items = await Self.shelfItems()
      done(ShelfItems.content(for: items, style: style))
    }
  }

  private static func shelfItems() async -> [ShelfItem] {
    guard let location = try? CatalogLocation(bundle: .main) else { return [] }
    #if DEBUG
    let isDebug = true
    #else
    let isDebug = false
    #endif
    let loader = ShelfLoader(
      location: location, isDebug: isDebug, fetcher: URLSessionFetcher(), time: SystemTime(),
      calendar: .autoupdatingCurrent, savedFile: .cachesDirectory.appending(path: "shelf.json")
    )
    return await loader.load()
  }
}
