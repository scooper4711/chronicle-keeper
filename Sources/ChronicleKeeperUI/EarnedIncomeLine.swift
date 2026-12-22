import ChronicleKeeperKit
import SwiftUI

/// The line under an adventure's gold for income earned after it and not on its chronicle sheet (R5.14): one per
/// adventure, typed as the player earned it.
struct EarnedIncomeLine: View {
    let group: LedgerGroup
    let line: LedgerLine
    let context: LedgerContext

    var body: some View {
        LedgerLineLayout(
            balance: line.balance, column: .income, context: context, narrow: .labelBesideAmount
        ) {
            Text("Income earned")
        } amount: {
            MoneyField(label: "Income earned after \(group.title)", amount: context.wealth.earnedIncome[group.id],
                       placeholder: "Not on sheet", currency: context.currency) { amount in
                let key = group.id
                context.change { wealth, _ in wealth.earnedIncome[key] = amount }
            }
        } actions: {
            // Holds the menu's column, so this balance lines up with those of the purchases.
            Text("")
        }
    }
}
