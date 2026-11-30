import Foundation
import Testing
@testable import ChronicleKeeperKit

/// The items every Pathfinder Society character has Access to (R5.7), and the ones that still need it.
struct SocietyAccessTests {
    private func purchase(_ name: String, id: String = "", rarity: Rarity = .uncommon) -> Purchase {
        Purchase(itemID: id, name: name, level: 2, rarity: rarity, unitPrice: 2_800)
    }

    private func marks(_ purchase: Purchase, in campaign: Campaign = .pathfinder2) -> [LegalityMark] {
        PurchaseLegality.marks(for: purchase, characterLevel: 5, campaign: campaign)
    }

    @Test func theSocietyGuidesAeonStonesAndWayfindersNeedNoAccess() {
        #expect(marks(purchase("Aeon Stone (Agate Ellipsoid)", id: "pf2e/47FmnpSOE96SJ8H4")).isEmpty)
        #expect(marks(purchase("Hummingbird Wayfinder", id: hummingbird)).isEmpty)
    }

    @Test func theWayfinderNeedsNoAccess() throws {
        let wayfinder = try #require(SocietyAccess.table.first { $0.name == "Wayfinder" })
        #expect(!wayfinder.ids.isEmpty)
        #expect(wayfinder.ids.allSatisfy { marks(purchase("Wayfinder", id: $0)).isEmpty })
    }

    /// The Core Rulebook's and GM Core's aeon stones are uncommon with no Society access.
    @Test func otherAeonStonesStillNeedAccess() {
        #expect(marks(purchase("Aeon Stone (Tourmaline Sphere)", id: "pf2e/tourmaline")) == [.notCommon(.uncommon)])
        #expect(marks(purchase("Aeon Stone (Tourmaline Sphere)")) == [.notCommon(.uncommon)])
    }

    /// Limited items need a boon, however common: the Chronicler and Razmiri wayfinders are left out.
    @Test func limitedWayfindersStillNeedAccess() {
        #expect(!SocietyAccess.names.contains("chronicler wayfinder"))
        #expect(!SocietyAccess.names.contains("razmiri wayfinder"))
        #expect(marks(purchase("Chronicler Wayfinder")) == [.notCommon(.uncommon)])
    }

    @Test func anItemTypedByHandIsKnownByItsName() {
        #expect(marks(purchase("  hummingbird   WAYFINDER ")).isEmpty)
        #expect(marks(purchase("Thieves’ Tools (Concealable)")).isEmpty)
    }

    /// An item from the data is known by its ID, so another printing with the same name isn't let through.
    @Test func anItemFromTheDataIsKnownByItsID() {
        #expect(marks(purchase("Hummingbird Wayfinder", id: "pf2e/someOtherPrinting")) == [.notCommon(.uncommon)])
    }

    @Test func onlyPathfinderSocietySecondEditionHasThem() {
        #expect(marks(purchase("Hummingbird Wayfinder"), in: .starfinder2) == [.notCommon(.uncommon)])
    }

    @Test func theLevelMarkStays() {
        let high = Purchase(name: "Homeward Wayfinder", level: 9, rarity: .uncommon, unitPrice: 1)
        #expect(marks(high) == [.aboveLevel(itemLevel: 9, limit: 5)])
    }

    @Test func everyEntryHasANameAndTheIDsAreTheItemDatas() {
        #expect(SocietyAccess.table.allSatisfy { !$0.name.isEmpty })
        #expect(SocietyAccess.itemIDs.allSatisfy { $0.hasPrefix("pf2e/") })
        #expect(SocietyAccess.table.count == 64)
    }

    private var hummingbird: String {
        SocietyAccess.table.first { $0.name == "Hummingbird Wayfinder" }?.ids.first ?? ""
    }
}
