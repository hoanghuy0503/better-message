/// How large the page is shown.
///
/// On a narrow page Facebook reduces the chat list to pictures, and without the text the app cannot
/// notice new messages. A larger page therefore needs a wider window.
public struct PageZoom: Equatable, Sendable {
    static let levels = [0.5, 0.75, 0.85, 1, 1.15, 1.25, 1.5, 1.75, 2]
    /// The chat list still shows text at 700 points and no longer does at about 600.
    private static let narrowestPage = 720.0
    private static let narrowestWindow = 900.0

    public let level: Double

    /// Uses the closest level there is, whatever was saved.
    public init(_ level: Double = 1) {
        self.level = Self.levels.min { abs($0 - level) < abs($1 - level) } ?? 1
    }

    public var minWindowWidth: Double { max(Self.narrowestWindow, Self.narrowestPage * level) }

    /// The next larger level whose window still fits on the screen.
    public func larger(screenWidth: Double) -> PageZoom? {
        Self.levels.first { $0 > level }.map(PageZoom.init).flatMap { $0.minWindowWidth <= screenWidth ? $0 : nil }
    }

    public var smaller: PageZoom? { Self.levels.last { $0 < level }.map(PageZoom.init) }
}
