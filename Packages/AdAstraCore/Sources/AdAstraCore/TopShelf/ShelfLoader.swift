import Foundation

public struct ShelfLoader: Sendable {
  public static let limitSeconds: Double = 3

  private let location: CatalogLocation
  private let isDebug: Bool
  private let fetcher: any Fetcher
  private let time: any TimeSource
  private let calendar: Calendar
  private let savedFile: URL

  public init(
    location: CatalogLocation, isDebug: Bool, fetcher: any Fetcher, time: any TimeSource, calendar: Calendar,
    savedFile: URL
  ) {
    self.location = location
    self.isDebug = isDebug
    self.fetcher = fetcher
    self.time = time
    self.calendar = calendar
    self.savedFile = savedFile
  }

  /// The last good list stands in for one that is late or broken. The system takes an empty answer as "show the still
  /// picture" and keeps it until it asks again.
  public func load() async -> [ShelfItem] {
    let decoder = CatalogDecoder(hosts: location.streamHosts(isDebug: isDebug))
    let clock = CorrectedTime(base: time)
    if let file = await fetchManifest(), let catalog = try? decoder.decode(file.data) {
      try? file.data.write(to: savedFile, options: .atomic)
      if let serverDate = file.serverDate { clock.observe(serverDate: serverDate) }
      return items(in: catalog, clock: clock)
    }
    guard let data = try? Data(contentsOf: savedFile), let catalog = try? decoder.decode(data)
    else { return [] }
    return items(in: catalog, clock: clock)
  }

  private func items(in catalog: Catalog, clock: CorrectedTime) -> [ShelfItem] {
    ShelfPlan.items(in: catalog, now: clock.now, calendar: calendar, clockOffset: clock.offsetSeconds)
  }

  private func fetchManifest() async -> FetchedFile? {
    let fetcher = fetcher
    let time = time
    let url = location.resolve(location.manifestURL)
    return await withTaskGroup(of: FetchedFile?.self) { group in
      group.addTask { try? await fetcher.fetch(url) }
      group.addTask {
        try? await time.sleep(for: Self.limitSeconds)
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
  }
}
