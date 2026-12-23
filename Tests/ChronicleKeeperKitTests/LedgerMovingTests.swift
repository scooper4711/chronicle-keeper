import Testing
@testable import ChronicleKeeperKit

/// Moving a purchase or a sale in the ledger (R5.5): what a dragged line carries, and where it can go.
struct LedgerMovingTests {
    private typealias Factory = WealthFactory

    @Test(arguments: [LedgerDragItem.Kind.purchase, .sale], ["rope", "8F2A-11", "pack:rope:2"])
    func aDraggedLineIsReadBackAsItWas(kind: LedgerDragItem.Kind, purchaseID: String) {
        let item = LedgerDragItem(kind: kind, purchaseID: purchaseID)
        #expect(LedgerDragItem(item.text) == item)
    }

    @Test(arguments: ["", "rope", "purchase", "purchase:", ":rope", "Purchase:rope", "https://example.com"])
    func textThatIsNotALedgerLineIsRefused(text: String) {
        #expect(LedgerDragItem(text) == nil)
    }

    @Test func aLineCanGoToTheStartAndEveryAdventure() {
        let ledger = WealthLedger(record: Factory.record())
        #expect(ledger.destinations().map(\.id) == ["", Factory.key(1), Factory.key(2), Factory.key(3)])
    }

    @Test func aSaleCanGoToItsPurchasesAdventureAndLaterOnes() {
        let ledger = WealthLedger(record: Factory.record())
        #expect(ledger.destinations(from: Factory.key(2)).map(\.id) == [Factory.key(2), Factory.key(3)])
    }

    @Test func nothingCanGoToTheAdventuresNoLongerListed() {
        var wealth = CharacterWealth()
        wealth.add(Factory.purchase("rope", price: 400, after: "gone#1"))
        let ledger = WealthLedger(record: Factory.record(wealth: wealth))
        #expect(ledger.groups.last?.place == .unlisted)
        #expect(ledger.destinations().map(\.id) == ["", Factory.key(1), Factory.key(2), Factory.key(3)])
        #expect(ledger.destinations(from: "gone#1").isEmpty)
    }

    @Test func nothingCanGoToARepeatNoReplayCovers() {
        let title = "#6-08: Upon Wheels and Rime"
        let sessions = [DuplicateFactory.session(title, day: 1), DuplicateFactory.session(title, day: 2)]
        let ledger = WealthLedger(record: DuplicateFactory.record(sessions))
        #expect(ledger.groups.map(\.isLocked) == [false, false, true])
        #expect(ledger.destinations().map(\.id) == ledger.groups.prefix(2).map(\.id))
    }
}
