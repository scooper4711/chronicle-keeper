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

    @Test func somethingSoldWhileTheListWasOpenStaysWhereItWasSold() {
        var wealth = wealth([("gear", ""), ("sword", "a")])
        wealth.sell("gear", after: "a", in: order)
        wealth.sell(["gear", "sword"], after: "c", in: order)
        #expect(wealth.purchases["gear"]?.soldAfter == "a")
        #expect(wealth.purchases["sword"]?.soldAfter == "c")
    }

    @Test func nothingIsOfferedUnderALockedAdventure() {
        let locked = LedgerOrder(keys: ["a", "b", "c"], locked: ["b"])
        #expect(wealth([("gear", "")]).sellable(after: "b", in: locked).isEmpty)
        #expect(wealth([("gear", "")]).sellable(after: "c", in: locked).map(\.id) == ["gear"])
    }

    @Test func nothingIsOfferedAfterAKeyTheLedgerDoesntKnow() {
        #expect(wealth([("gear", "")]).sellable(after: "unlisted", in: order).isEmpty)
    }

    @Test func nothingBoughtAfterARepeatNoReplayCoversIsOffered() throws {
        let wheels = "#6-08: Upon Wheels and Rime"
        let sessions = [DuplicateFactory.session(wheels, day: 1), DuplicateFactory.session(wheels, day: 2),
                        DuplicateFactory.session("#6-09: Tides of the Glass Sea", day: 3)]
        let (repeated, later) = (sessions[1].keyWithinCharacter, sessions[2].keyWithinCharacter)
        var settings = CharacterSettings()
        settings.wealth.add(Purchase(id: "cloak", name: "Cloak", unitPrice: 100, boughtAfter: repeated))
        let locked = DuplicateFactory.record(sessions, settings: settings)
        #expect(settings.wealth.sellable(after: later, in: WealthLedger(record: locked).order).isEmpty)
        settings.wealth.replays[repeated] = true
        let replayed = DuplicateFactory.record(sessions, settings: settings)
        #expect(settings.wealth.sellable(after: later, in: WealthLedger(record: replayed).order).map(\.id) == ["cloak"])
    }
}
