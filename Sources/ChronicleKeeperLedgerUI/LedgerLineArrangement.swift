import SwiftUI

/// Places a ledger line's parts for the width it is offered: in columns, with the label beside its one amount, or with
/// the label above the figures (`LedgerNarrowLine`).
///
/// It goes by the columns' fixed widths, so each part is made and measured once. `ViewThatFits` made every version of
/// every line to pick one, which was most of the wait for a long character's page (#311). The parts are the same views
/// in every version, so a field keeps its text and its focus when the width changes.
struct LedgerLineArrangement: Layout {
    /// The subviews, in this order. An empty part takes no room.
    enum Part: Int, CaseIterable {
        case label, note, amount, balance, actions
    }

    enum Version {
        case columns, labelBesideAmount, labelAbove
    }

    typealias Measure = (Part, _ width: CGFloat) -> CGSize

    let column: LedgerAmountColumn
    let narrow: LedgerNarrowLine

    private static let rowSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard hasEveryPart(subviews) else { return .zero }
        // Never narrower than the figures, and as high as it is at the width it answers with.
        let width = max(Self.width(offered: proposal.width), narrowestWidth)
        let frames = frames(forWidth: width, measure: measure(subviews))
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal _: ProposedViewSize, subviews: Subviews, cache _: inout ()) {
        guard hasEveryPart(subviews) else { return }
        let frames = frames(forWidth: bounds.width, measure: measure(subviews))
        for (part, frame) in zip(Part.allCases, frames) {
            subviews[part.rawValue].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: offered(to: part, of: bounds.width), height: nil))
        }
    }

    /// A line built with another number of views is a mistake in the code: a debug build stops on it, the released app
    /// goes on.
    private func hasEveryPart(_ subviews: Subviews) -> Bool {
        let isComplete = subviews.count == Part.allCases.count
        assert(isComplete, "A ledger line needs \(Part.allCases.count) parts, not \(subviews.count)")
        return isComplete
    }

    private func measure(_ subviews: Subviews) -> Measure {
        { part, width in subviews[part.rawValue].sizeThatFits(ProposedViewSize(width: width, height: nil)) }
    }

    /// Asked for its ideal width, or offered no end of it, a line shows its columns.
    private static func width(offered: CGFloat?) -> CGFloat {
        guard let offered, offered.isFinite else { return columnsWidth }
        return offered
    }

    // MARK: - Widths

    /// The narrowest line with all its columns.
    static var columnsWidth: CGFloat {
        LedgerColumn.minimumLabel + LedgerColumn.income + LedgerColumn.change + LedgerColumn.balance
            + LedgerColumn.actions + 4 * LedgerColumn.spacing
    }

    /// The narrowest line with its label beside its one amount.
    var besideWidth: CGFloat { LedgerColumn.compactLabel + LedgerColumn.spacing + figuresWidth }

    private var narrowestWidth: CGFloat { figuresWidth }

    /// The line's own amount, its balance and its menu.
    private var figuresWidth: CGFloat {
        amountWidth + LedgerColumn.balance + LedgerColumn.actions + 2 * LedgerColumn.spacing
    }

    private var amountWidth: CGFloat { column == .income ? LedgerColumn.income : LedgerColumn.change }

    func version(forWidth width: CGFloat) -> Version {
        if width >= Self.columnsWidth { return .columns }
        return narrow == .labelBesideAmount && width >= besideWidth ? .labelBesideAmount : .labelAbove
    }

    /// The width a part is offered in a line this wide.
    private func offered(to part: Part, of width: CGFloat) -> CGFloat {
        switch (part, version(forWidth: width)) {
        case (.label, .columns), (.note, .columns):
            width - (Self.columnsWidth - LedgerColumn.minimumLabel)
        case (.label, .labelBesideAmount): width - LedgerColumn.spacing - figuresWidth
        case (.label, .labelAbove), (.note, _): width
        case (.amount, _): amountWidth
        case (.balance, _): LedgerColumn.balance
        case (.actions, _): LedgerColumn.actions
        }
    }

    // MARK: - Frames

    /// Where each part goes, in the order of `Part`, given its size at a width.
    func frames(forWidth width: CGFloat, measure: Measure) -> [CGRect] {
        let sizes = Part.allCases.map { measure($0, offered(to: $0, of: width)) }
        let label = sizes[Part.label.rawValue], note = sizes[Part.note.rawValue]
        let noteRoom = note.height > 0 ? Self.rowSpacing + note.height : 0
        let figures = Part.allCases.suffix(3)
        let figuresHeight = figures.map { sizes[$0.rawValue].height }.max() ?? 0

        let row: (top: CGFloat, height: CGFloat), labelTop: CGFloat, noteTop: CGFloat
        switch version(forWidth: width) {
        case .columns:
            row = (0, max(label.height + noteRoom, figuresHeight))
            labelTop = (row.height - label.height - noteRoom) / 2
            noteTop = labelTop + label.height + Self.rowSpacing
        case .labelBesideAmount:
            row = (0, max(label.height, figuresHeight))
            labelTop = (row.height - label.height) / 2
            noteTop = row.height + Self.rowSpacing
        case .labelAbove:
            row = (label.height + noteRoom + Self.rowSpacing, figuresHeight)
            labelTop = 0
            noteTop = label.height + Self.rowSpacing
        }
        return [
            CGRect(origin: CGPoint(x: 0, y: labelTop), size: label),
            CGRect(origin: CGPoint(x: 0, y: note.height > 0 ? noteTop : labelTop), size: note)
        ] + figures.map { part in
            let size = sizes[part.rawValue]
            return CGRect(origin: CGPoint(x: figureStart(part, size.width, in: width),
                                          y: row.top + (row.height - size.height) / 2), size: size)
        }
    }

    /// A figure ends where its column does; the menu is in the middle of its own.
    private func figureStart(_ part: Part, _ partWidth: CGFloat, in width: CGFloat) -> CGFloat {
        let balanceEnd = width - LedgerColumn.actions - LedgerColumn.spacing
        let changeEnd = balanceEnd - LedgerColumn.balance - LedgerColumn.spacing
        switch part {
        case .actions: return width - (LedgerColumn.actions + partWidth) / 2
        case .balance: return balanceEnd - partWidth
        default:
            let isBeforeEmptyColumn = column == .income && version(forWidth: width) == .columns
            return changeEnd - (isBeforeEmptyColumn ? LedgerColumn.change + LedgerColumn.spacing : 0) - partWidth
        }
    }
}
