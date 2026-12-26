import UIKit

enum PrivacyPolicy {
  static let text: String = {
    guard let url = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt"),
          let text = try? String(contentsOf: url, encoding: .utf8)
    else { return "" }
    return text
  }()
}

enum PolicyText {
  static let lineGap: CGFloat = 14
  static let blockGap: CGFloat = 26

  /// The mark that begins a line of the file, and how the line is drawn.
  enum Kind: String, CaseIterable {
    case title = "# ", heading = "## ", bullet = "- ", body = ""

    fileprivate func font(size: CGFloat) -> UIFont {
      switch self {
      case .title: .systemFont(ofSize: size * 1.9, weight: .bold)
      case .heading: .systemFont(ofSize: size * 1.25, weight: .bold)
      case .bullet, .body: .systemFont(ofSize: size, weight: .medium)
      }
    }

    fileprivate var headingLevel: Int? {
      switch self {
      case .title: 1
      case .heading: 2
      case .bullet, .body: nil
      }
    }
  }

  struct Line: Equatable {
    let kind: Kind
    let text: String
    let startsBlock: Bool
  }

  static func lines(in text: String) -> [Line] {
    text.components(separatedBy: "\n\n").flatMap { block in
      block.split(separator: "\n").enumerated().map { index, line in
        let kind = Kind.allCases.first { line.hasPrefix($0.rawValue) } ?? .body
        return Line(kind: kind, text: String(line.dropFirst(kind.rawValue.count)), startsBlock: index == 0)
      }
    }
  }

  /// One paragraph per line, with the gap after it that the page puts before the next line.
  static func attributed(_ text: String, size: CGFloat, color: UIColor) -> NSAttributedString {
    let lines = lines(in: text)
    let result = NSMutableAttributedString()
    for (index, line) in lines.enumerated() {
      let style = NSMutableParagraphStyle()
      let isLast = index == lines.count - 1
      let isHeading = line.kind == .heading
      style.paragraphSpacing = isLast ? 0 : lineGap + (lines[index + 1].startsBlock && !isHeading ? blockGap : 0)
      if line.kind == .bullet {
        style.headIndent = size
        style.tabStops = [NSTextTab(textAlignment: .left, location: size)]
      }
      var attributes: [NSAttributedString.Key: Any] = [
        .font: line.kind.font(size: size), .foregroundColor: color, .paragraphStyle: style,
      ]
      attributes[.accessibilityTextHeadingLevel] = line.kind.headingLevel
      let words = (line.kind == .bullet ? "•\t" : "") + line.text
      result.append(NSAttributedString(string: words + (isLast ? "" : "\n"), attributes: attributes))
    }
    return result
  }
}

/// Where the text is, in points, as the page reports it.
struct PolicyScroll: Equatable {
  var offset: CGFloat = 0
  var viewport: CGFloat = 0
  var content: CGFloat = 0

  var isAtEnd: Bool { offset >= max(0, content - viewport) - 1 }
  var probe: String { "\(Int(offset)) \(Int(viewport)) \(Int(content))" }
}

enum PolicyPage {
  static let fraction: CGFloat = 0.8

  /// Where a press of Down or Up takes the text from `offset`: most of a screen, and not past either end.
  static func target(from offset: CGFloat, forward: Bool, viewport: CGFloat, content: CGFloat) -> CGFloat {
    let moved = offset + (forward ? 1 : -1) * viewport * fraction
    return min(max(moved, 0), max(0, content - viewport))
  }
}
