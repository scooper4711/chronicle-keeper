import ChronicleKeeperKit
import Foundation
import RecordFiles
import Testing

/// What a line of a backup does to what the app has: nothing may be lost without a word.
@Suite struct RestoredLineTests {
    private let potion = RecordFixture.settings[RecordFixture.valeria]?.wealth.purchases["p2"]
    private let reading = RecordFixture.settings[RecordFixture.valeria]?.wealth.sheetReadings["1234#1"]

    private func purchase(_ text: String) throws -> PurchasesFile.Row {
        try #require(PurchasesFile.rows(in: try CSVTable(data: Data(text.utf8))).first)
    }

    private func sheet(_ text: String) throws -> SheetsFile.Row {
        try #require(SheetsFile.rows(in: try CSVTable(data: Data(text.utf8))).first)
    }

    @Test func aMissingColumnKeepsWhatThePurchaseHas() throws {
        var expected = try #require(potion)
        expected.quantity = 5
        #expect(try purchase("Purchase ID,Quantity\np2,5\n").restored(over: potion, in: .gold) == expected)
    }

    @Test func aLinkKeepsTheNamesWhoseColumnsAreMissing() throws {
        let kind = "aLaterKind"
        let same = try purchase("Purchase ID,Access Kind\np2,\(kind)\n").restored(over: potion, in: .gold)
        #expect(same == potion)
        let other = try purchase("Purchase ID,Access Kind,Access ID\np2,\(kind),boon 7\n")
            .restored(over: potion, in: .gold)
        #expect(other?.accessLink?.sourceID == "boon 7")
        #expect(other?.accessLink?.sourceName.isEmpty == true)
        #expect(try purchase("Purchase ID,Access Kind\np2,\n").restored(over: potion, in: .gold)?.accessLink == nil)
    }

    @Test(arguments: [
        "Quantity\np2,1.5", "Rarity\np2,Uncomon", "Level\np2,high", "Price\np2,lots", "Price\np2,0.001",
        "Bought After\np2,somewhere", "Added\np2,yesterday"
    ])
    func aPurchaseThatCannotBeReadWaits(text: String) throws {
        #expect(try purchase("Purchase ID," + text).restored(over: potion, in: .gold) == nil)
    }

    @Test func aPurchaseIsNeverPutOverAnother() throws {
        #expect(try purchase("Purchase ID,Quantity\np9,5\n").restored(over: potion, in: .gold) == nil)
    }

    @Test func aNewPurchaseNeedsWhatEveryPurchaseHas() throws {
        let whole = "Purchase ID,Item,Price,Bought After ID\np9,Oil,0.01,start\n"
        #expect(try purchase(whole).restored(over: nil, in: .gold)?.boughtAfter.isEmpty == true)
        #expect(try purchase("Purchase ID,Item,Price\np9,Oil,0.01\n").restored(over: nil, in: .gold) == nil)
        #expect(try purchase("Purchase ID,Item,Bought After ID\np9,Oil,start\n").restored(over: nil, in: .gold) == nil)
    }

    @Test func aMissingColumnKeepsWhatTheSheetHas() throws {
        var expected = try #require(reading)
        expected.xp = 4
        #expect(try sheet("Session ID,XP\n1234#1,4\n").restored(over: reading, in: .gold) == expected)
    }

    @Test func anEmptyCellEmptiesTheSheetsField() throws {
        var expected = try #require(reading)
        expected.title = nil
        #expect(try sheet("Session ID,Title\n1234#1,\n").restored(over: reading, in: .gold) == expected)
    }

    @Test(arguments: [
        "XP\n1234#1,four", "Scenario\n1234#1,the fair", "Played On\n1234#1,2/4/2026", "Levels\n1234#1,4 to 1",
        "Gold\n1234#1,lots", "Added\n1234#1,yesterday"
    ])
    func aSheetThatCannotBeReadWaits(text: String) throws {
        #expect(try sheet("Session ID," + text).restored(over: reading, in: .gold) == nil)
    }

    /// The app makes a path of both names, and moves or deletes the file there.
    @Test(arguments: [
        "../../Chronicles/123456-2001/1234#1", "123456-2001/../x", "/etc/passwd", "x", "a/b/c", "a/", ".hidden/x",
        "a\\b/c", "a:b/c"
    ])
    func aNameThatLeadsAwayIsNotRead(name: String) throws {
        #expect(try sheet("Session ID,File\n1234#1,\(name)\n").file == .unreadable(name))
        let table = try CSVTable(data: Data("Character,Portrait\n2001,../\(name)\n".utf8))
        #expect(CharactersFile.rows(in: table).first?.portrait == .unreadable("../" + name))
    }
}
