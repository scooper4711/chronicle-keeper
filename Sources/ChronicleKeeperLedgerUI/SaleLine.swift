import ChronicleKeeperKit
import SwiftUI

/// A sale, under the adventure it followed: "Sold: Longsword" and what it brought back (R5.4).
struct SaleLine: View {
    let purchase: Purchase
    let line: LedgerLine
    let context: LedgerContext

    var body: some View {
        LedgerLineLayout(balance: line.balance, column: .boughtAndSold, context: context) {
            HStack(spacing: 4) {
                ItemIcon(itemID: purchase.itemID).opacity(0.6)
                Text("Sold: \(purchase.name)" + (purchase.quantity > 1 ? " ×\(purchase.quantity)" : ""))
                    .quiet()
            }
        } amount: {
            MoneyChangeText(amount: line.amount, context: context)
        } actions: {
            Menu { menu } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel("Actions for the sale of \(purchase.name)")
        }
        .contentShape(Rectangle())
        .contextMenu { menu }
        .draggable(LedgerDragItem(kind: .sale, purchaseID: purchase.id).text)
    }

    @ViewBuilder private var menu: some View {
        Menu("Move To") {
            DestinationButtons(context: context, from: purchase.boughtAfter) { key in
                context.change { wealth, order in wealth.sell(purchase.id, after: key, in: order) }
            }
        }
        Button("Undo Sale") {
            context.change { wealth, _ in wealth.undoSale(of: purchase.id) }
        }
    }
}

/// One button per place a line can go: starting funds and each adventure, from `from` on when given. When there's
/// none, says what to do instead of showing an empty menu.
struct DestinationButtons: View {
    let context: LedgerContext
    let from: String?
    let choose: (String) -> Void

    var body: some View {
        let groups = context.ledger.destinations(from: from)
        if groups.isEmpty {
            // A purchase whose adventure paizo.com no longer lists can't be placed against the others.
            Text("Move the purchase to an adventure first")
        }
        ForEach(groups) { group in
            Button(group.title) { choose(group.id) }
        }
    }
}
