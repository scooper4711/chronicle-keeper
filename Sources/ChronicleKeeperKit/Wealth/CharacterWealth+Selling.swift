import Foundation

extension CharacterWealth {
    /// What can be sold after an adventure from its own place in the ledger (R5.15): what was bought before it and
    /// isn't sold yet, in the order it was bought, then by name. Nothing bought after a repeat no Replay covers
    /// (R5.12), nothing under a locked adventure, and nothing after a key the ledger doesn't know.
    public func sellable(after key: String, in order: LedgerOrder) -> [Purchase] {
        guard order.contains(key), !order.isLocked(key) else { return [] }
        let position = order.position(of: key)
        return purchases.values
            .filter { !$0.isSold && !order.isLocked($0.boughtAfter) && order.position(of: $0.boughtAfter) < position }
            .sorted { first, second in
                let (one, two) = (order.position(of: first.boughtAfter), order.position(of: second.boughtAfter))
                return (one, first.name, first.id) < (two, second.name, second.id)
            }
    }

    /// Sells several purchases after an adventure, as one change, so they are saved together (R5.15). One sold by
    /// now (on another device, while the list was open) is left where it was sold.
    public mutating func sell(_ ids: some Sequence<String>, after key: String, in order: LedgerOrder) {
        for id in ids where purchases[id]?.isSold == false { sell(id, after: key, in: order) }
    }
}
