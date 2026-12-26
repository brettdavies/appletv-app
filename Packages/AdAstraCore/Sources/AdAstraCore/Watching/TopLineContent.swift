/// What the Gallery's top line shows. The gear is always there.
public struct TopLineContent: Sendable, Equatable {
  public enum Button: Sendable, Equatable {
    case first, multiview, search, settings
  }

  public enum First: Sendable, Equatable {
    /// `short` is for a button without room for `text`.
    case nextLaunch(launchID: String, text: String, short: String)
    /// `name` is the broadcast's name, or "2 broadcasts" for two or more.
    case watchLive(name: String)

    public var label: String {
      switch self {
      case let .nextLaunch(_, text, _): text
      case let .watchLive(name): "Watch Live, \(name)"
      }
    }
  }

  public var first: First?
  public var hasMultiview: Bool
  public var hasSearch: Bool

  public init(first: First?, hasMultiview: Bool, hasSearch: Bool) {
    self.first = first
    self.hasMultiview = hasMultiview
    self.hasSearch = hasSearch
  }

  /// The words are always the wanted ones. While a button of the line has focus, that button stays, and no button comes
  /// in front of the others, because it would push them along.
  public static func next(current: TopLineContent, wanted: TopLineContent, focused: Button?) -> TopLineContent {
    guard let focused else { return wanted }
    var line = wanted
    if current.first == nil { line.first = nil }
    if focused == .first, wanted.first == nil { line.first = current.first }
    if focused == .multiview || line.first == nil { line.hasMultiview = wanted.hasMultiview || current.hasMultiview }
    if focused == .search { line.hasSearch = wanted.hasSearch || current.hasSearch }
    return line
  }
}
