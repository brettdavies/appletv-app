import Foundation

public struct TileRect: Sendable, Equatable {
  public var x: Double
  public var y: Double
  public var width: Double
  public var height: Double

  public init(x: Double, y: Double, width: Double, height: Double) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }

  public var minX: Double { x }
  public var minY: Double { y }
  public var maxX: Double { x + width }
  public var maxY: Double { y + height }

  public func outset(by amount: Double) -> TileRect {
    TileRect(x: x - amount, y: y - amount, width: width + 2 * amount, height: height + 2 * amount)
  }

  public func union(_ other: TileRect) -> TileRect {
    let left = min(minX, other.minX)
    let top = min(minY, other.minY)
    return TileRect(x: left, y: top, width: max(maxX, other.maxX) - left, height: max(maxY, other.maxY) - top)
  }

  public func contains(_ other: TileRect) -> Bool {
    other.minX >= minX && other.maxX <= maxX && other.minY >= minY && other.maxY <= maxY
  }

  public func intersects(_ other: TileRect) -> Bool {
    minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY
  }
}

public struct TileFrame: Sendable, Equatable {
  public let picture: TileRect
  public let strip: Double

  public init(picture: TileRect, strip: Double = TileLayout.titleHeight) {
    self.picture = picture
    self.strip = strip
  }

  public var outline: TileRect { picture.outset(by: TileLayout.outlineGap + TileLayout.outlineWidth) }

  public var title: TileRect {
    TileRect(
      x: picture.x, y: picture.maxY + TileLayout.titleGap,
      width: picture.width, height: strip
    )
  }

  public var bounds: TileRect { outline.union(title) }
}

public enum TileLayout {
  public static let maxPictures = 4
  public static let outlineGap = 3.0
  public static let outlineWidth = 5.0
  public static let titleGap = 10.0
  public static let titleHeight = 34.0
  public static let maxStrip = 60.0
  public static let narrowTitleWidth = 700.0

  static let liftedTop = 68.0
  static let liftedHeight = 502.0

  private static let two = [rect(88, 277, 852, 479), rect(980, 277, 852, 479)]
  private static let lineWidth = 900.0
  private static let lowestLineTop = 944.0
  private static let hintTop = 984.0
  private static let hintClearance = 6.0
  public static let hintWidth = 440.0
  public static let largeHintWidth = 680.0
  public static let largeHintStrip = 37.0

  public static func isNarrow(_ width: Double) -> Bool { width < narrowTitleWidth }

  /// With four pictures at large text the pair is too wide for the lower titles' line: Controls stays there and Full
  /// Screen moves between the rows.
  public static func splitsHint(forPictures count: Int, strip: Double) -> Bool {
    count >= maxPictures && strip > largeHintStrip
  }

  /// The place of Full Screen when `splitsHint`, otherwise nil. It is centered on the more line's row, and starts at
  /// the left picture's edge when that line is in use, which then ends at the right picture's edge. Its symbol and words run a point taller than the title line,
  /// which the rows' gap has room for.
  public static func fullScreenHint(forPictures count: Int, strip: Double, moreLineInUse: Bool) -> TileRect? {
    guard splitsHint(forPictures: count, strip: strip) else { return nil }
    let line = moreLine(forPictures: count, strip: strip)
    let left = frames(forPictures: count, strip: strip)[2].picture.x
    return TileRect(x: moreLineInUse ? left : (1920 - hintWidth) / 2, y: line.y - 2, width: hintWidth, height: line.height + 4)
  }

  public static func isBottom(_ index: Int, ofPictures count: Int) -> Bool {
    let pictures = frames(forPictures: count).map(\.picture)
    guard pictures.indices.contains(index) else { return false }
    let this = pictures[index]
    return !pictures.contains { $0.minY > this.minY && $0.minX < this.maxX && this.minX < $0.maxX }
  }

  public static func frames(forPictures count: Int, strip: Double = titleHeight) -> [TileFrame] {
    let strip = min(max(strip, titleHeight), maxStrip)
    let pictures: [TileRect] =
      switch count {
      case ..<1: []
      case 1: [two[0]]
      case 2: two
      case 3: three(strip)
      default: four(strip)
      }
    return pictures.map { TileFrame(picture: $0, strip: strip) }
  }

  public static func lifted(_ frames: [TileFrame]) -> [TileFrame] {
    guard let first = frames.first else { return [] }
    let group = frames.dropFirst().reduce(first.picture) { $0.union($1.picture) }
    let scale = min(1, liftedHeight / group.height)
    return frames.map { frame in
      let picture = frame.picture
      let moved = TileRect(
        x: 960 + scale * (picture.x - 960), y: liftedTop + scale * (picture.y - group.y),
        width: scale * picture.width, height: scale * picture.height
      )
      return TileFrame(picture: moved, strip: frame.strip)
    }
  }

  public static func moreLine(forPictures count: Int, strip: Double = titleHeight) -> TileRect {
    let strip = min(max(strip, titleHeight), maxStrip)
    let all = frames(forPictures: count, strip: strip)
    let height = strip - 2
    let x = (1920 - lineWidth) / 2
    if count >= maxPictures, let first = all.first {
      let x = splitsHint(forPictures: count, strip: strip) ? all[3].picture.maxX - lineWidth : x
      return TileRect(x: x, y: first.title.maxY + 5, width: lineWidth, height: height)
    }
    let bottom = all.map(\.bounds.maxY).max() ?? 0
    return TileRect(x: x, y: max(lowestLineTop, bottom + 6), width: lineWidth, height: height)
  }

  /// With four pictures the hint takes the lower titles' own line between them; otherwise it is centered at the
  /// bottom and steps below any line in `avoiding` that it would touch.
  public static func hint(forPictures count: Int, strip: Double = titleHeight, avoiding lines: [TileRect] = []) -> TileRect {
    let strip = min(max(strip, titleHeight), maxStrip)
    let all = frames(forPictures: max(2, count), strip: strip)
    if count >= maxPictures, all.count >= maxPictures {
      let gap = TogetherRules.hintGap
      let left = all[2].picture.maxX - gap
      return TileRect(x: left, y: all[2].title.y, width: all[3].picture.x + gap - left, height: strip)
    }
    let width = strip > largeHintStrip ? largeHintWidth : hintWidth
    var place = TileRect(x: (1920 - width) / 2, y: hintTop, width: width, height: strip)
    for line in lines.sorted(by: { $0.minY < $1.minY }) where place.intersects(line.outset(by: hintClearance)) {
      place.y = line.maxY + hintClearance
    }
    return place
  }

  private static func three(_ strip: Double) -> [TileRect] {
    [rect(88, 184, 1184, 666), rect(1312, 184, 520, 292), rect(1312, 524 + strip, 520, 292)]
  }

  private static func four(_ strip: Double) -> [TileRect] {
    let between = 44 + (strip - titleHeight)
    let height = 461 - strip - between / 2
    let width = height * 16 / 9
    let left = (1920 - 2 * width - 40) / 2
    let lower = 68 + height + titleGap + strip + between + outlineGap + outlineWidth
    return [
      rect(left, 68, width, height), rect(left + width + 40, 68, width, height),
      rect(left, lower, width, height), rect(left + width + 40, lower, width, height),
    ]
  }

  private static func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> TileRect {
    TileRect(x: x, y: y, width: width, height: height)
  }
}
