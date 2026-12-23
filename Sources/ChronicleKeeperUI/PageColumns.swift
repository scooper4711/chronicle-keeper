import SwiftUI

/// A page's parts in two columns where the page is offered enough width, else one below another in order (R12.10). A
/// style never moves things, so Flat and Painted lay out alike.
///
/// The parts are its subviews, taken in pairs, the first of each pair in the first column and the second in the
/// second. Each column stacks its own parts, so a long one leaves no gap beside it. A part whose partner is empty
/// spans both columns, below everything above it. One tree of views whichever the layout, so crossing the width keeps
/// every part's state: a purchase being typed, an open popover or picker. The choice is made from the width offered,
/// never from the page's own size, so a window made narrow again goes back to one column instead of overflowing.
struct PageColumnsLayout: Layout {
    let spacing: CGFloat

    /// The narrowest page in two columns: each column wide enough for a section's full form, not its narrow one.
    static var minimumWidth: CGFloat { 1000 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let frames = Self.frames(forWidth: width, spacing: spacing, count: subviews.count) { index, width in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        let frames = Self.frames(forWidth: bounds.width, spacing: spacing, count: subviews.count) { index, width in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        for (subview, frame) in zip(subviews, frames) {
            // The height is left to the part, as when it was measured. Given that height back, a long part shares it
            // out among its texts again, and cut or shrank some of them: "Before the…", a small "−1 gp" (#236).
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(width: frame.width, height: nil))
        }
    }

    /// Where each of `count` parts goes, given a part's height at a width. An empty part takes no room, and no
    /// spacing either.
    static func frames(forWidth width: CGFloat, spacing: CGFloat, count: Int,
                       height: (Int, CGFloat) -> CGFloat) -> [CGRect] {
        guard let split = split(forWidth: width, spacing: spacing) else {
            var top: CGFloat = 0
            return (0..<count).map { index in
                let tall = height(index, width)
                defer { if tall > 0 { top += tall + spacing } }
                return CGRect(x: 0, y: top, width: width, height: tall)
            }
        }
        var frames = [CGRect](repeating: .zero, count: count)
        var tops: (left: CGFloat, right: CGFloat) = (0, 0)
        for first in stride(from: 0, to: count, by: 2) {
            let second = first + 1
            let left = height(first, split.primary)
            let right = second < count ? height(second, split.secondary) : 0
            if left == 0 || right == 0 {
                let alone = left == 0 && second < count ? second : first
                let top = max(tops.left, tops.right)
                let tall = height(alone, width)
                frames[alone] = CGRect(x: 0, y: top, width: width, height: tall)
                if tall > 0 { tops = (top + tall + spacing, top + tall + spacing) }
            } else {
                frames[first] = CGRect(x: 0, y: tops.left, width: split.primary, height: left)
                frames[second] = CGRect(x: split.primary + spacing, y: tops.right, width: split.secondary,
                                        height: right)
                tops = (tops.left + left + spacing, tops.right + right + spacing)
            }
        }
        return frames
    }

    /// The columns' widths, or nil below `minimumWidth`. The second column gets three eighths, as the banners, the
    /// ledger and the notes need less room than the header, the adventures and the boons.
    static func split(forWidth width: CGFloat, spacing: CGFloat) -> (primary: CGFloat, secondary: CGFloat)? {
        // An unbounded proposal would give infinite and NaN widths.
        guard width.isFinite, width >= minimumWidth else { return nil }
        let secondary = ((width - spacing) * 3 / 8).rounded(.down)
        return (width - spacing - secondary, secondary)
    }
}
