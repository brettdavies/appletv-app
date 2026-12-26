import AdAstraCore
import Foundation

struct StillRowItem: Identifiable {
  /// The landing a Land Together still names beside its day, in the words the viewer chose.
  struct Landing {
    let title: String
    let words: LaunchWords
  }

  let video: Video
  let caption: String
  let label: String
  let progress: Double?
  let chosenPosition: Int?
  /// A landing's name and its day need a second line at large text.
  let captionLines: Int

  var id: String { video.id }
  var isLive: Bool { video.isLive }
  var pictureURL: URL? { video.images.smallOrWide }

  init(
    video: Video, placeSeconds: Double?, now: Date, calendar: Calendar, isPlaying: Bool = false,
    chosenPosition: Int? = nil, landing: Landing? = nil
  ) {
    self.video = video
    self.chosenPosition = chosenPosition
    let line = landing.flatMap { landing in
      video.isLive ? nil : TogetherWords.landingLine(
        title: landing.title, day: LaunchDateText.day(video.date, calendar: calendar), words: landing.words
      )
    }
    captionLines = line == nil ? 1 : 2
    caption = line?.shown ?? GalleryRules.caption(for: video, now: now, calendar: calendar)
    var spoken = GalleryRules.label(
      for: video, placeSeconds: placeSeconds, now: now, calendar: calendar, when: line?.spoken
    )
    if let chosenPosition { spoken += ", " + TogetherWords.chosenLabel(position: chosenPosition) }
    label = isPlaying ? "\(spoken), playing" : spoken
    progress = GalleryRules.progress(of: video, placeSeconds: placeSeconds)
  }
}
