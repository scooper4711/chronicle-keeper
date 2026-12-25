import ChronicleKeeperKit
import Foundation

/// The text of a money field while someone types in it, beside what the text started from.
struct TypedAmount {
    var text = ""
    /// The text as the field itself last put it there, or as it was last kept: what differs was typed since.
    private var settledText = ""
    /// The saved amount the typing started from.
    private var startingAmount: Int?

    var trimmedText: String { text.trimmingCharacters(in: .whitespaces) }
    var isEdited: Bool { trimmedText != settledText }

    /// Puts a saved amount in the field.
    mutating func show(_ amount: Int?, in currency: Currency) {
        text = amount.map { Money.format($0, in: currency) } ?? ""
        settledText = text
        startingAmount = amount
    }

    /// The amount to save when the app leaves the foreground in the middle of typing, since the app may be ended
    /// there; the text stays, so the typing can go on. Nil when there's nothing to keep: nothing was typed, the text
    /// isn't an amount (an emptied field may be about to get its new one), or the saved amount isn't the one the
    /// typing started from any more, as another device changed it meanwhile.
    mutating func amountToKeep(over savedAmount: Int?, in currency: Currency) -> Int? {
        guard isEdited, savedAmount == startingAmount, let amount = Money.parse(trimmedText, in: currency),
              amount != savedAmount else { return nil }
        settledText = trimmedText
        startingAmount = amount
        return amount
    }

    /// Saves what's typed so far, when there's something to keep. An app that quits is gone right after this, so
    /// nothing here may wait.
    mutating func keep(over savedAmount: Int?, in currency: Currency, commit: (Int?) -> Void) {
        if let amount = amountToKeep(over: savedAmount, in: currency) { commit(amount) }
    }
}
