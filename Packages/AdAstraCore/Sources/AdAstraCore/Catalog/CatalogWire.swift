import Foundation

struct RawVersion: Decodable {
  let schemaVersion: Int
}

struct Lossy<Value: Decodable>: Decodable {
  let value: Value?

  init(from decoder: any Decoder) {
    value = try? decoder.singleValueContainer().decode(Value.self)
  }
}

struct RawCatalog: Decodable {
  let generatedAt: Date
  let refreshSeconds: Int
  let videos: [Lossy<RawVideo>]
  let launches: [Lossy<RawLaunch>]
  let history: String?

  private enum Keys: String, CodingKey {
    case generatedAt, refreshSeconds, videos, launches, history
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: Keys.self)
    generatedAt = try container.decode(Date.self, forKey: .generatedAt)
    refreshSeconds = try container.decode(Int.self, forKey: .refreshSeconds)
    videos = try Self.firstItems(of: container.nestedUnkeyedContainer(forKey: .videos), limit: CatalogDecoder.maxVideos)
    launches = try Self.firstItems(
      of: container.nestedUnkeyedContainer(forKey: .launches), limit: CatalogDecoder.maxLaunches
    )
    history = try container.decodeIfPresent(Lossy<String>.self, forKey: .history)?.value
  }

  private static func firstItems<Item: Decodable>(
    of list: UnkeyedDecodingContainer, limit: Int
  ) throws -> [Lossy<Item>] {
    var list = list
    var items: [Lossy<Item>] = []
    while !list.isAtEnd, items.count < limit {
      try items.append(list.decode(Lossy<Item>.self))
    }
    return items
  }
}

struct RawVideo: Decodable {
  struct Images: Decodable {
    let wide: String?
    let small: String?
  }

  let id: String
  let kind: String
  let title: String
  let shortTitle: String?
  let description: String
  let date: Date
  let state: String?
  let streamUrl: String?
  let durationSeconds: Int?
  let launchId: String?
  let images: Images?
  let momentsUrl: String?
  let captionedStreamUrl: String?
}

struct RawLaunch: Decodable {
  let id: String
  let title: String
  let shortTitle: String?
  let url: String?
  let plannedLiftoffAt: Date?
  let plannedPrecision: String?
  let rocket: Lossy<String>?
  let landingSite: Lossy<String>?
  let landings: Lossy<[String]>?
  let liftoffSignedOff: Lossy<Bool>?
  let countdownClipUrl: Lossy<String>?
}
