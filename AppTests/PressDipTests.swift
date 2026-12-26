@testable import AdAstraTV
import XCTest

final class PressDipTests: XCTestCase {
  func testAPressMakesAButtonSmallerExceptWithReduceMotion() {
    XCTAssertLessThan(PressDip.scale(isPressed: true, reduceMotion: false), 1)
    XCTAssertEqual(PressDip.scale(isPressed: false, reduceMotion: false), 1)
    XCTAssertEqual(PressDip.scale(isPressed: true, reduceMotion: true), 1)
  }
}
