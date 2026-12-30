import CoreGraphics
import Testing
@testable import ChronicleKeeperLedgerUI

/// Where a ledger line's parts go at each width (#211, #311).
struct LedgerLineArrangementTests {
    private let field = LedgerLineArrangement(column: .income, narrow: .labelBesideAmount)
    private let purchase = LedgerLineArrangement(column: .boughtAndSold, narrow: .labelAbove)

    /// A label that needs `labelWidth` on one line and wraps to a second below it; figures as wide as given.
    private func measure(
        labelWidth: CGFloat = 60, noteHeight: CGFloat = 0
    ) -> LedgerLineArrangement.Measure {
        { part, width in
            switch part {
            case .label: CGSize(width: min(labelWidth, width), height: labelWidth > width ? 32 : 16)
            case .note: CGSize(width: noteHeight > 0 ? width : 0, height: noteHeight)
            case .amount: CGSize(width: width, height: 24)
            case .balance: CGSize(width: 40, height: 16)
            case .actions: CGSize(width: 16, height: 16)
            }
        }
    }

    @Test func aFieldLineChangesItsVersionExactlyWhereItsColumnsEnd() {
        #expect(field.version(forWidth: 466) == .columns)
        #expect(field.version(forWidth: 465.5) == .labelBesideAmount)
        #expect(field.version(forWidth: 318) == .labelBesideAmount)
        #expect(field.version(forWidth: 317.5) == .labelAbove)
    }

    @Test func aPurchaseGoesStraightToItsLabelAbove() {
        #expect(purchase.version(forWidth: 466) == .columns)
        #expect(purchase.version(forWidth: 465.5) == .labelAbove)
    }

    @Test func theFiguresEndWhereTheirColumnsDo() {
        let frames = field.frames(forWidth: 500, measure: measure())
        // The menu's 24, the balance's 90, bought and sold's 90 and the income's 110, 8 apart.
        #expect(frames[4].midX == 488)
        #expect(frames[3].maxX == 468)
        #expect(frames[2].maxX == 272)
        #expect(purchase.frames(forWidth: 500, measure: measure())[2].maxX == 370)
    }

    @Test func aNarrowFieldLineLeavesOutTheEmptyColumn() {
        let frames = field.frames(forWidth: 400, measure: measure())
        #expect(frames[2].maxX == 270)
        #expect(frames[0].midY == frames[2].midY)
    }

    /// The note is under the label where there are columns, and under the whole line beside the amount.
    @Test func theNoteHasTheRoomItsVersionGivesIt() {
        let wide = field.frames(forWidth: 500, measure: measure(noteHeight: 12))
        #expect(wide[1].minY == wide[0].maxY + 4)
        #expect(wide[1].width == 154)
        let narrow = field.frames(forWidth: 400, measure: measure(noteHeight: 12))
        #expect(narrow[1].minY == narrow[2].maxY + 4)
        #expect(narrow[1].width == 400)
    }

    @Test func aLabelAboveHasTheWholeWidthAndTheFiguresComeUnderIt() {
        let frames = purchase.frames(forWidth: 300, measure: measure(labelWidth: 280, noteHeight: 12))
        #expect(frames[0].height == 16)
        #expect(frames[1].minY == 20)
        #expect(frames[2].minY == 36)
    }

    /// At every width, no part goes past the line's sides or over another.
    @Test(arguments: [CGFloat](stride(from: 248, through: 900, by: 0.5)))
    func nothingOverlaps(width: CGFloat) {
        for line in [field, purchase] {
            let frames = line.frames(forWidth: width, measure: measure(labelWidth: 400, noteHeight: 12))
            for (index, frame) in frames.enumerated() {
                #expect(frame.minX >= 0 && frame.maxX <= width && frame.minY >= 0)
                for other in frames.dropFirst(index + 1) { #expect(!frame.intersects(other)) }
            }
        }
    }
}
