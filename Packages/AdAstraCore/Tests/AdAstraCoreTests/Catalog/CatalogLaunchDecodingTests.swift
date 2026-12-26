@testable import AdAstraCore
import XCTest

final class CatalogLaunchDecodingTests: XCTestCase {
  private typealias Build = ManifestBuilder

  func testBrokenLaunchEntriesAreSkippedAndEveryVideoStays() throws {
    let url = "\(Build.serverRoot)/launches/ok.json"
    let launches: [[String: Any]] = [
      ["id": "ok", "title": "Fine", "url": url],
      ["id": "no-title", "url": url],
      ["id": "bad-time", "title": "T", "plannedLiftoffAt": "soon", "plannedPrecision": "minute"],
      ["id": "has space", "title": "T"],
    ]
    let videos = (1 ... 3).map { Build.video("v\($0)") }
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), ["ok"])
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2", "v3"])
  }

  func testBothFieldsAreReadByTheirNames() throws {
    let launches: [[String: Any]] = [
      ["id": "a", "title": "A", "rocket": "falcon-9", "landingSite": "drone-ship"],
      ["id": "b", "title": "B", "rocket": "falcon-heavy", "landingSite": "land"],
      ["id": "c", "title": "C", "rocket": "starship", "landingSite": "tower"],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.rocket), [.falcon9, .falconHeavy, .starship])
    XCTAssertEqual(catalog.launches.map(\.landingSite), [.droneShip, .land, .tower])
  }

  func testAMissingNullUnknownOrWronglyTypedFieldIsNilAndTheLaunchAndEveryVideoStay() throws {
    let launches: [[String: Any]] = [
      ["id": "missing", "title": "T"],
      ["id": "null", "title": "T", "rocket": NSNull(), "landingSite": NSNull()],
      ["id": "unknown", "title": "T", "rocket": "new-glenn", "landingSite": "balloon"],
      ["id": "number", "title": "T", "rocket": 9, "landingSite": 2],
      ["id": "list", "title": "T", "rocket": ["falcon-9"], "landingSite": ["land": true]],
      ["id": "flag", "title": "T", "rocket": true, "landingSite": false],
      ["id": "good", "title": "T", "rocket": "starship", "landingSite": "tower"],
    ]
    let videos = (1 ... 3).map { Build.video("v\($0)", ["launchId": "number"]) }
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), ["missing", "null", "unknown", "number", "list", "flag", "good"])
    XCTAssertEqual(catalog.launches.dropLast().compactMap(\.rocket), [])
    XCTAssertEqual(catalog.launches.dropLast().compactMap(\.landingSite), [])
    XCTAssertEqual(catalog.launches.last?.rocket, .starship)
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2", "v3"])
  }

  func testOneBadFieldDoesNotCostTheOther() throws {
    let launches: [[String: Any]] = [
      ["id": "a", "title": "T", "rocket": 7, "landingSite": "land"],
      ["id": "b", "title": "T", "rocket": "falcon-9", "landingSite": 7],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.rocket), [nil, .falcon9])
    XCTAssertEqual(catalog.launches.map(\.landingSite), [.land, nil])
  }

  func testLandingsAreReadInOrderAndAMissingOrEmptyFieldIsAnEmptyList() throws {
    let launches: [[String: Any]] = [
      ["id": "both", "title": "T", "landings": ["Booster Catch", "Ship Catch"]],
      ["id": "missing", "title": "T"],
      ["id": "empty", "title": "T", "landings": [String]()],
      ["id": "null", "title": "T", "landings": NSNull()],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.landings), [["Booster Catch", "Ship Catch"], [], [], []])
  }

  func testWronglyTypedLandingsLoseTheFieldAndNeverTheLaunchOrItsOtherFields() throws {
    let launches: [[String: Any]] = [
      ["id": "text", "title": "T", "rocket": "starship", "landings": "Booster Catch"],
      ["id": "number", "title": "T", "rocket": "starship", "landings": 3],
      ["id": "item", "title": "T", "rocket": "starship", "landings": ["Booster Catch", 7]],
      ["id": "object", "title": "T", "rocket": "starship", "landings": ["title": "Booster Catch"]],
      ["id": "good", "title": "T", "rocket": "starship", "landings": ["Booster Catch"]],
    ]
    let videos = (1 ... 2).map { Build.video("v\($0)") }
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), ["text", "number", "item", "object", "good"])
    XCTAssertEqual(catalog.launches.map(\.landings), [[], [], [], [], ["Booster Catch"]])
    XCTAssertEqual(catalog.launches.map(\.rocket), Array(repeating: .starship, count: 5))
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2"])
  }

  func testOnlyTheFirstTwentyLandingsAreKept() throws {
    let titles = (1 ... 21).map { "Landing \($0)" }
    let launches: [[String: Any]] = [
      ["id": "twenty", "title": "T", "landings": Array(titles.prefix(20))],
      ["id": "many", "title": "T", "landings": titles],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.landings.count), [20, 20])
    XCTAssertEqual(catalog.launches[1].landings, Array(titles.prefix(20)))
  }

  func testOnlyATrueLiftoffSignedOffCountsAndAnythingElseCostsNeitherTheLaunchNorItsOtherFields() throws {
    let fields: [String: Any] = ["title": "T", "rocket": "starship", "landings": ["Booster Catch"]]
    let values: [(String, Any?)] = [
      ("yes", true), ("missing", nil), ("no", false), ("null", NSNull()), ("text", "yes"), ("number", 1),
    ]
    let launches = values.map { id, value -> [String: Any] in
      var launch = fields.merging(["id": id]) { first, _ in first }
      if let value { launch["liftoffSignedOff"] = value }
      return launch
    }
    let videos = (1 ... 2).map { Build.video("v\($0)") }
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(videos: videos, launches: launches))
    XCTAssertEqual(catalog.launches.map(\.id), values.map(\.0))
    XCTAssertEqual(catalog.launches.map(\.isLiftoffSignedOff), [true, false, false, false, false, false])
    XCTAssertEqual(catalog.launches.map(\.rocket), Array(repeating: .starship, count: 6))
    XCTAssertEqual(catalog.launches.map(\.landings), Array(repeating: ["Booster Catch"], count: 6))
    XCTAssertEqual(catalog.videos.map(\.id), ["v1", "v2"])
  }

  func testACountdownClipFromAnotherHostOrOfAnotherTypeIsDroppedAndTheLaunchStays() throws {
    let good = "\(Build.serverRoot)/shelf/a.m3u8"
    let launches: [[String: Any]] = [
      ["id": "a", "title": "T", "countdownClipUrl": good],
      ["id": "b", "title": "T", "countdownClipUrl": "https://other.example.com/b.m3u8"],
      ["id": "c", "title": "T", "countdownClipUrl": 7],
    ]
    let catalog = try CatalogDecoder(hosts: Build.hosts()).decode(Build.manifest(launches: launches))
    XCTAssertEqual(catalog.launches.map(\.countdownClipURL), [URL(string: good), nil, nil])
  }
}
