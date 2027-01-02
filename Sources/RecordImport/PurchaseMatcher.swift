import ChronicleKeeperKit

/// Tells the purchases a character has from the new ones, so that the same file twice adds nothing.
struct PurchaseMatcher {
    /// What is the same without an ID.
    private struct Kind: Hashable {
        let name: String
        let price: Int
        let quantity: Int

        init(_ purchase: Purchase) {
            name = PlainText.ofItem(purchase.name)
            price = purchase.unitPrice
            quantity = purchase.quantity
        }
    }

    private struct Placed: Hashable {
        let kind: Kind
        let boughtAfter: String

        init(_ purchase: Purchase) {
            kind = Kind(purchase)
            boughtAfter = purchase.boughtAfter
        }
    }

    enum Result {
        case new
        /// The app has it: found by its ID or by what it is.
        case has(Purchase)
        /// It came from this very line, so the app has it whatever the player made of it since.
        case cameFromHere(Purchase)
        case elsewhere(Purchase)
    }

    private var open: [String: Purchase]
    private var results: [String: Result] = [:]

    init(_ purchases: [String: Purchase]) {
        open = purchases
    }

    /// By the line's own ID. Each purchase answers to one line, so of k equal lines and m equal purchases, k minus m
    /// lines are new.
    mutating func match(_ drafts: [PurchaseDraft]) -> [String: Result] {
        for draft in drafts {
            guard let id = draft.line.row.purchaseID.value, let purchase = open[id] else { continue }
            take(purchase, for: draft, as: Result.has)
        }
        for draft in rest(of: drafts) {
            if let purchase = open[draft.line.ownID] { take(purchase, for: draft, as: Result.cameFromHere) }
        }
        // First the ones sold alike, so that a sale goes to a purchase without one only when it has to.
        matchEqual(drafts) { $0.soldAfter == $1.soldAfter }
        matchEqual(drafts) { _, _ in true }
        let elsewhere = Dictionary(grouping: inOrder(open.values), by: Kind.init)
        for draft in rest(of: drafts) {
            let other = draft.line.answer.isAnother ? nil : elsewhere[Kind(draft.purchase)]?.first
            results[draft.line.ownID] = other.map(Result.elsewhere) ?? .new
        }
        return results
    }

    private mutating func matchEqual(_ drafts: [PurchaseDraft], where fits: (Purchase, Purchase) -> Bool) {
        var equal = Dictionary(grouping: inOrder(open.values), by: Placed.init)
        for draft in rest(of: drafts) {
            let placed = Placed(draft.purchase)
            guard let index = equal[placed]?.firstIndex(where: { fits($0, draft.purchase) }),
                  let purchase = equal[placed]?.remove(at: index) else { continue }
            take(purchase, for: draft, as: Result.has)
        }
    }

    private mutating func take(_ purchase: Purchase, for draft: PurchaseDraft, as result: (Purchase) -> Result) {
        open[purchase.id] = nil
        results[draft.line.ownID] = result(purchase)
    }

    private func rest(of drafts: [PurchaseDraft]) -> [PurchaseDraft] {
        drafts.filter { results[$0.line.ownID] == nil }
    }

    private func inOrder(_ purchases: some Collection<Purchase>) -> [Purchase] {
        purchases.sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }
    }
}
