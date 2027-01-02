import CoreGraphics

/// How large the picture of a PDF's page is. A PDF gives its page any size it likes, so every picture the app draws of
/// one gets its size here, from the page's media box, which is also the box that is drawn.
public struct PagePicture: Equatable, Sendable {
    /// In pixels.
    public let width: Int
    public let height: Int
    /// Pixels per point of the page.
    public let scale: CGFloat

    /// What a picture may have at most. A Letter page at the width text recognition gets is 2,400 by 3,106.
    static let longestSide: CGFloat = 10_000
    static let mostPixels: CGFloat = 25_000_000
    /// The sides a page can have, in points: up to some 350 meters.
    private static let sides: ClosedRange<CGFloat> = 1...1_000_000

    /// Whether it is the size of a page at all: zero, a negative or an infinite side isn't.
    public static func isPage(_ size: CGSize) -> Bool {
        sides.contains(size.width) && sides.contains(size.height)
    }

    /// Smaller than asked for where the picture would be too large, such as of a very long page; nil when `page` isn't
    /// the size of one, or `wanted` isn't above zero.
    public init?(of page: CGSize, scale wanted: CGFloat) {
        guard Self.isPage(page), wanted > 0 else { return nil }
        scale = min(
            wanted, Self.longestSide / max(page.width, page.height),
            (Self.mostPixels / (page.width * page.height)).squareRoot())
        width = max(1, Int((page.width * scale).rounded()))
        height = max(1, Int((page.height * scale).rounded()))
    }

    public init?(of page: CGSize, width: CGFloat) {
        guard Self.isPage(page) else { return nil }
        self.init(of: page, scale: width / page.width)
    }
}
