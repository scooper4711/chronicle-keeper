import ChronicleKeeperKit

/// Finds the items a file names in the item list. Not the ledger's search, which looks for parts of a name as it is
/// typed: here exactly one item has to have the name, and none or several are never guessed at.
public struct ItemFinder: Sendable {
    /// An item, and whether the name that found it says how many come for the price.
    struct Found {
        let item: PricedItem
        let hasCount: Bool

        /// The name the purchase gets.
        var name: String { hasCount ? item.purchaseName : item.name }
    }

    private let list: ItemPriceList
    private let byName: [ItemGame: [String: [Found]]]

    /// Keep it between previews: reading every name takes a moment.
    public init(_ list: ItemPriceList) {
        self.list = list
        var byName: [ItemGame: [String: [Found]]] = [:]
        for item in list.items {
            for name in Set([item.name, item.purchaseName]) {
                let found = Found(item: item, hasCount: name == item.purchaseName)
                byName[item.game, default: [:]][PlainText.ofItem(name), default: []].append(found)
            }
        }
        self.byName = byName
    }

    /// The item with this ID, or else the only one of this name.
    func item(id: String?, name: String, game: ItemGame) -> Found? {
        let named = byName[game]?[PlainText.ofItem(name)] ?? []
        if let item = id.flatMap(list.item), item.game == game {
            return named.first { $0.item.id == item.id } ?? Found(item: item, hasCount: item.batchSize == 1)
        }
        return named.count == 1 ? named.first : nil
    }
}
