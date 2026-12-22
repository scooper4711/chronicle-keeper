import ChronicleKeeperKit
import PaintedSkins
import SwiftUI

/// A group's title on its plate; a locked group's is gray. Flat has no plate.
struct GroupHeaderPaint: ViewModifier {
    let isLocked: Bool
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content.padding(.horizontal, 10).padding(.vertical, 8)
                .skinFace(.groupHeader) { $0 }
                .grayscale(isLocked ? 1 : 0)
        }
    }
}

/// The room around a ledger group's title. Painted, its plate is as wide as the stripes under it.
struct LedgerTitleRoom: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content.padding(.horizontal, room)
    }

    /// Starship's plate has a dark rim, so it is its teal that meets the stripes.
    private var room: CGFloat {
        switch skin.id {
        case .flat: 6
        case .starship: 0
        default: LedgerStripe.paintedRoom
        }
    }
}

/// A ledger line's stripe. Its content is 6 points from the ledger's side in both styles, under the column titles.
struct LedgerStripe: ViewModifier {
    static let paintedRoom: CGFloat = 3

    let isFilled: Bool
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 6 - room)
            .background(isFilled ? Color.primary.opacity(0.05) : .clear)
            .padding(.horizontal, room)
    }

    private var room: CGFloat { skin.id == .flat ? 0 : Self.paintedRoom }
}
