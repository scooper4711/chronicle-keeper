import Foundation
import OrganizedPlay

extension [AdventureRow] {
    /// These rows with newer ones added. A newer row replaces the one with its number in its campaign, so a correction
    /// at Warhorn arrives; the other rows stay as they are. A row without a number, or with levels no character can
    /// have, isn't taken.
    public func corrected(by newer: [AdventureRow]) -> [AdventureRow] {
        newer.reduce(into: self) { rows, row in
            guard let number = row.number, row.levels != nil else { return }
            if let index = rows.firstIndex(where: { $0.number == number }) {
                rows[index] = row
            } else {
                rows.append(row)
            }
        }
    }
}

extension AdventureRow {
    /// "PFS2 6-04"; nil for an adventure without a number.
    fileprivate var number: String? {
        AdventureCode.code(inText: WarhornName.paizoTitle(of: name)).map { "\(campaign) \($0)" }
    }

    /// The levels, where they are ones a character can have.
    var levels: ClosedRange<Int>? {
        guard let lowest, let highest, 1 <= lowest, lowest <= highest, highest <= 20 else { return nil }
        return lowest...highest
    }
}
