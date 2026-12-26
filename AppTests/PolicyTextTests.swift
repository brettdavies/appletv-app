@testable import AdAstraTV
import XCTest

final class PolicyTextTests: XCTestCase {
  private func spacings(_ text: NSAttributedString) -> [CGFloat] {
    var result: [CGFloat] = []
    text.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: text.length)) { value, _, _ in
      result.append((value as? NSParagraphStyle)?.paragraphSpacing ?? -1)
    }
    return result
  }

  func testAMarkMakesAHeadingOrABulletAndIsNotShown() throws {
    let text = PolicyText.attributed("# One\n\n## Two\n\n- Three\nFour", size: 29, color: .white)
    XCTAssertEqual(text.string, "One\nTwo\n•\tThree\nFour")
    func attribute(_ key: NSAttributedString.Key, of words: String) -> Any? {
      text.attribute(key, at: (text.string as NSString).range(of: words).location, effectiveRange: nil)
    }
    let sizes = try ["One", "Two", "Three"].map { try XCTUnwrap(attribute(.font, of: $0) as? UIFont).pointSize }
    XCTAssertEqual(sizes, sizes.sorted(by: >))
    XCTAssertEqual(attribute(.accessibilityTextHeadingLevel, of: "Two") as? Int, 2)
    XCTAssertNil(attribute(.accessibilityTextHeadingLevel, of: "Three"))
    let bullet = try XCTUnwrap(attribute(.paragraphStyle, of: "Three") as? NSParagraphStyle)
    XCTAssertGreaterThan(bullet.headIndent, 0, "a bullet's second line starts under its mark")
  }

  func testEachLineIsOneParagraphInOrderAndABlankLineStartsABlock() {
    let lines = PolicyText.lines(in: "ONE\n\nTwo\nThree\n\nFour")
    XCTAssertEqual(lines.map(\.text), ["ONE", "Two", "Three", "Four"])
    XCTAssertEqual(lines.map(\.startsBlock), [true, true, false, true])
    let text = PolicyText.attributed("ONE\n\nTwo\nThree\n\nFour", size: 29, color: .white)
    XCTAssertEqual(text.string, "ONE\nTwo\nThree\nFour")
  }

  func testTheGapAfterALineIsTheLineGapAndAnotherBlockGapBeforeTheNextBlock() {
    let text = PolicyText.attributed("ONE\n\nTwo\nThree\n\nFour", size: 29, color: .white)
    let gap = PolicyText.lineGap
    let block = PolicyText.blockGap
    XCTAssertEqual(spacings(text), [gap + block, gap, gap + block, 0])
  }

  func testTheFontAndColourAreTheOnesTheLinesAlwaysHad() throws {
    let text = PolicyText.attributed("Line", size: 41, color: .red)
    let font = try XCTUnwrap(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
    XCTAssertEqual(font, UIFont.systemFont(ofSize: 41, weight: .medium))
    XCTAssertEqual(text.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor, .red)
  }

  func testTheBundledPolicyLosesNoWordsAndHasNoEmptyLine() {
    let words: (String) -> [String] = { $0.split(whereSeparator: \.isWhitespace).map(String.init) }
    let text = PolicyText.attributed(PrivacyPolicy.text, size: 29, color: .white)
    XCTAssertGreaterThan(text.length, 2000)
    let marks: Set = ["#", "##", "-", "•"]
    XCTAssertEqual(words(text.string).filter { !marks.contains($0) }, words(PrivacyPolicy.text).filter { !marks.contains($0) })
    XCTAssertFalse(text.string.contains("\n\n"))
  }

  func testAPressMovesAboutEightyPercentOfAScreenAndStopsAtEitherEnd() {
    func target(_ offset: CGFloat, forward: Bool, content: CGFloat = 5000) -> CGFloat {
      PolicyPage.target(from: offset, forward: forward, viewport: 1000, content: content)
    }
    XCTAssertEqual(target(0, forward: true), 800)
    XCTAssertEqual(target(800, forward: true), 1600)
    XCTAssertEqual(target(3900, forward: true), 4000)
    XCTAssertEqual(target(4000, forward: true), 4000)
    XCTAssertEqual(target(800, forward: false), 0)
    XCTAssertEqual(target(0, forward: false), 0)
    XCTAssertEqual(target(0, forward: true, content: 900), 0)
    XCTAssertEqual(target(0, forward: false, content: 900), 0)
  }

  func testThePageLeavesTheLastTwoLinesOfTheLargestTextInView() {
    let viewport: CGFloat = 1080
    let kept = viewport - viewport * PolicyPage.fraction
    let line = UIFont.systemFont(ofSize: 29 * 2.3, weight: .medium).lineHeight + PolicyText.lineGap
    XCTAssertGreaterThanOrEqual(kept, 2 * line)
  }

  func testTheEndIsWhereTheOffsetReachesTheContentLessTheViewport() {
    func isAtEnd(_ offset: CGFloat, content: CGFloat = 5000) -> Bool {
      PolicyScroll(offset: offset, viewport: 1000, content: content).isAtEnd
    }
    XCTAssertFalse(isAtEnd(0))
    XCTAssertFalse(isAtEnd(3000))
    XCTAssertTrue(isAtEnd(3999.5))
    XCTAssertTrue(isAtEnd(4000))
    XCTAssertTrue(isAtEnd(0, content: 900))
  }
}
