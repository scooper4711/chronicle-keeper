import Testing
@testable import ChronicleKeeperKit

/// Sell Inventory (R5.15): what can be sold after an adventure, and selling several at once.
struct SellInventoryTests {
    private let order = LedgerOrder(keys: ["a", "b", "c"])

    private func wealth(_ purchases: [(id: String, after: String)]) -> CharacterWealth {
        var wealth = CharacterWealth()
        for (id, key) in purchases {
            wealth.add(Purchase(id: id, name: id, unitPrice: 100, boughtAfter: key))
        }
        return wealth
    }

    @Test func onlyWhatWasBoughtBeforeTheAdventureIsOffered() {
        let wealth = wealth([("gear", ""), ("sword", "a"), ("rope", "b"), ("later", "c")])
        #expect(wealth.sellable(after: "b", in: order).map(\.id) == ["gear", "sword"])
        #expect(wealth.sellable(after: "c", in: order).map(\.id) == ["gear", "sword", "rope"])
    }

    @Test func nothingIsOfferedBeforeTheFirstAdventureOrUnderStartingGold() {
        let wealth = wealth([("gear", ""), ("sword", "a")])
        #expect(wealth.sellable(after: "", in: order).isEmpty)
        #expect(wealth.sellable(after: "a", in: order).map(\.id) == ["gear"])
    }

    @Test func whatIsSoldIsntOfferedAgain() {
        var wealth = wealth([("gear", ""), ("sword", "a")])
        wealth.sell("sword", after: "b", in: order)
        #expect(wealth.sellable(after: "c", in: order).map(\.id) == ["gear"])
    }

    @Test func theListRunsInTheOrderThingsWereBoughtThenByName() {
        let wealth = wealth([("rope", "b"), ("axe", "b"), ("gear", "")])
        #expect(wealth.sellable(after: "c", in: order).map(\.id) == ["gear", "axe", "rope"])
    }

    @Test func severalSellTogetherAfterTheAdventure() {
        var wealth = wealth([("gear", ""), ("sword", "a"), ("rope", "a")])
        wealth.sell(["gear", "rope"], after: "b", in: order)
        #expect(wealth.purchases["gear"]?.soldAfter == "b")
        #expect(wealth.purchases["rope"]?.soldAfter == "b")
        #expect(wealth.purchases["sword"]?.isSold == false)
    }
}
