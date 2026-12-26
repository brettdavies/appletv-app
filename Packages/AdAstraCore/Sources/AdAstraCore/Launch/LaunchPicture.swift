import Foundation

/// The picture that stands for a launch: its own, else the newest finished broadcast's of the same rocket. A borrowed
/// one is always named by `line`.
public enum LaunchPicture {
  public static func video(for launchID: String, in catalog: Catalog) -> Video? {
    let pictured = catalog.videos.filter { $0.images.wideOrSmall != nil }
    if let own = pictured.filter({ $0.launchID == launchID }).max(by: { $0.date < $1.date }) { return own }
    guard let rocket = catalog.launches.first(where: { $0.id == launchID })?.rocket else { return nil }
    let sameRocket = Set(catalog.launches.filter { $0.rocket == rocket }.map(\.id))
    return pictured.filter { $0.state == .ended && $0.launchID.map(sameRocket.contains) == true }.max { $0.date < $1.date }
  }

  public static func line(for picture: Video, launchID: String, now: Date, calendar: Calendar) -> String? {
    guard picture.launchID != launchID else { return nil }
    return "Pictured: \(picture.shortName), \(GalleryRules.caption(for: picture, now: now, calendar: calendar))"
  }
}
