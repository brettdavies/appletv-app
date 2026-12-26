import Foundation

public enum CatalogError: Error, Equatable {
  case notJSON
  case missingField(String)
  case unsupportedVersion
  case tooLarge
}

public struct CatalogDecoder: Sendable {
  public static let supportedVersion = 1
  public static let maxBytes = 1_000_000
  public static let maxVideos = 1000
  public static let maxLaunches = 1000
  public static let maxLandings = 20
  public static let maxTitleScalars = 200
  public static let maxDurationSeconds = 2_592_000

  private let hosts: StreamHosts

  public init(hosts: StreamHosts) {
    self.hosts = hosts
  }

  public func decode(_ data: Data) throws -> Catalog {
    guard data.count <= Self.maxBytes else { throw CatalogError.tooLarge }
    guard (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else {
      throw CatalogError.notJSON
    }
    let decoder = JSONDecoder()
    guard (try? decoder.decode(RawVersion.self, from: data))?.schemaVersion == Self.supportedVersion else {
      throw CatalogError.unsupportedVersion
    }
    decoder.dateDecodingStrategy = .custom(Self.decodeTime)
    let raw: RawCatalog
    do {
      raw = try decoder.decode(RawCatalog.self, from: data)
    } catch let error as DecodingError {
      throw CatalogError.missingField(Self.fieldName(of: error))
    }
    return Catalog(
      generatedAt: raw.generatedAt,
      refreshSeconds: raw.refreshSeconds,
      videos: firstOfEachID(raw.videos.compactMap { $0.value.flatMap(video) }),
      launches: firstOfEachID(raw.launches.compactMap { $0.value.flatMap(launch) }),
      history: Self.url(raw.history, allowedBy: hosts.allowsCatalogFile).flatMap {
        Self.historyFileName(of: $0) == nil ? nil : $0
      }
    )
  }

  private func video(_ raw: RawVideo) -> Video? {
    guard Self.isValidID(raw.id), let kind = VideoKind(rawValue: raw.kind) else { return nil }
    var state: BroadcastState?
    if kind == .broadcast {
      guard let known = raw.state.flatMap(BroadcastState.init(rawValue:)) else { return nil }
      state = known
    }
    var streamURL: URL?
    if let address = raw.streamUrl {
      guard let url = Self.url(address, allowedBy: hosts.allowsStream) else { return nil }
      streamURL = url
    } else if kind == .postedVideo || state == .live {
      return nil
    }
    return Video(
      id: raw.id,
      kind: kind,
      title: Self.capped(raw.title),
      shortTitle: raw.shortTitle.map(Self.capped),
      description: raw.description,
      date: raw.date,
      state: state,
      streamURL: streamURL,
      durationSeconds: raw.durationSeconds.flatMap { (1 ... Self.maxDurationSeconds).contains($0) ? $0 : nil },
      launchID: raw.launchId.flatMap { Self.isValidID($0) ? $0 : nil },
      images: VideoImages(
        wide: Self.url(raw.images?.wide, allowedBy: hosts.allowsCatalogFile),
        small: Self.url(raw.images?.small, allowedBy: hosts.allowsCatalogFile)
      ),
      momentsURL: Self.url(raw.momentsUrl, allowedBy: hosts.allowsCatalogFile),
      captionedStreamURL: streamURL == nil
        ? nil : Self.url(raw.captionedStreamUrl, allowedBy: hosts.allowsCatalogFile)
    )
  }

  private func launch(_ raw: RawLaunch) -> LaunchEntry? {
    guard Self.isValidID(raw.id) else { return nil }
    let precision = raw.plannedPrecision.flatMap(PlannedPrecision.init(rawValue:))
    let hasPlan = raw.plannedLiftoffAt != nil && precision != nil
    return LaunchEntry(
      id: raw.id,
      title: Self.capped(raw.title),
      shortTitle: raw.shortTitle.map(Self.capped),
      url: Self.url(raw.url, allowedBy: hosts.allowsCatalogFile),
      plannedLiftoffAt: hasPlan ? raw.plannedLiftoffAt : nil,
      plannedPrecision: hasPlan ? precision : nil,
      rocket: raw.rocket?.value.flatMap(Rocket.init(rawValue:)),
      landingSite: raw.landingSite?.value.flatMap(LandingSite.init(rawValue:)),
      landings: Array((raw.landings?.value ?? []).prefix(Self.maxLandings)),
      isLiftoffSignedOff: raw.liftoffSignedOff?.value == true,
      countdownClipURL: Self.url(raw.countdownClipUrl?.value, allowedBy: hosts.allowsCatalogFile)
    )
  }

  private func firstOfEachID<Item: Identifiable>(_ items: [Item]) -> [Item] where Item.ID == String {
    var seen = Set<String>()
    return items.filter { seen.insert($0.id).inserted }
  }

  private static func capped(_ title: String) -> String {
    String(title.unicodeScalars.prefix(maxTitleScalars))
  }

  private static func url(_ string: String?, allowedBy allows: (URL) -> Bool) -> URL? {
    guard let string, string.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
          let url = URL(string: string, encodingInvalidCharacters: false), allows(url)
    else { return nil }
    return url
  }

  static func isHistoryFileName(_ name: String) -> Bool {
    name.hasSuffix(".json") && isValidID(String(name.dropLast(".json".count)))
  }

  static func historyFileName(of url: URL) -> String? {
    let parts = url.path(percentEncoded: true).split(separator: "/", omittingEmptySubsequences: false)
    let isDotSegment = { (part: Substring) in [".", ".."].contains(part.removingPercentEncoding ?? "") }
    guard let last = parts.last, !parts.contains(where: isDotSegment), isHistoryFileName(String(last)) else {
      return nil
    }
    return String(last)
  }

  static func isValidID(_ id: String) -> Bool {
    (1 ... 64).contains(id.utf8.count)
      && id.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 65 && $0 <= 90) || ($0 >= 97 && $0 <= 122) || $0 == 45 || $0 == 95 }
  }

  static func decodeTime(_ decoder: any Decoder) throws -> Date {
    let string = try decoder.singleValueContainer().decode(String.self)
    guard string.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z/) != nil,
          let date = try? Date(string, strategy: .iso8601)
    else {
      throw DecodingError.dataCorrupted(
        .init(codingPath: decoder.codingPath, debugDescription: "Not a UTC time in whole seconds")
      )
    }
    return date
  }

  private static func fieldName(of error: DecodingError) -> String {
    if case let .keyNotFound(key, _) = error { return key.stringValue }
    switch error {
    case let .typeMismatch(_, context), let .valueNotFound(_, context), let .dataCorrupted(context),
         let .keyNotFound(_, context):
      return context.codingPath.first?.stringValue ?? "catalog"
    @unknown default:
      return "catalog"
    }
  }
}
