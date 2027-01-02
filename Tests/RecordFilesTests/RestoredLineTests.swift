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
        "Quantity\np2,0", "Quantity\np2,1000", "Quantity\np2,-1", "Level\np2,31", "Level\np2,-1", "Price\np2,-1",
        "Price\np2,90000000000000000",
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
        "Levels\n1234#1,1 to 31", "Levels\n1234#1,0 to 4",
        "Gold\n1234#1,lots", "Gold\n1234#1,-4", "Gold\n1234#1,100000001", "Added\n1234#1,yesterday",
        "XP\n1234#1,-1", "XP\n1234#1,1000"
    ])
    func aSheetThatCannotBeReadWaits(text: String) throws {
        #expect(try sheet("Session ID," + text).restored(over: reading, in: .gold) == nil)
    }

    @Test(arguments: ["1,50", "1.5", "007,5", "1000"])
    func aQuantityThatCannotBeReadKeepsItsText(text: String) throws {
        #expect(try purchase("Purchase ID;Quantity\np2;\(text)\n").quantity == .unreadable(text))
    }

    @Test(arguments: ["0,001", "0.001 gp"])
    func aFractionOfACopperKeepsItsText(text: String) throws {
        #expect(try purchase("Purchase ID;Price\np2;\(text)\n").price == .unreadable(text))
    }

    /// What is worked out from it must not overflow, as that would end the app.
    @Test func theMostAFileMayBringStillAddsUp() throws {
        let text = "Purchase ID,Price,Quantity\np2,100000000,999\n"
        let most = try #require(try purchase(text).restored(over: potion, in: .gold))
        #expect(!most.cost.multipliedReportingOverflow(by: 1000).overflow)
    }

    @Test(arguments: ["Gold", "Earned Income"], ["-1", "100000001", "99999999999999999999999999999999"])
    func anAmountNobodyMeansLeavesTheSessionAlone(heading: String, amount: String) throws {
        let table = try CSVTable(data: Data("Session ID,\(heading)\n1234#1,\(amount)\n".utf8))
        let row = try #require(SessionsFile.rows(in: table).first)
        #expect((heading == "Gold" ? row.gold : row.earnedIncome) == .unreadable(amount))
    }

    @Test func aLevelOrAnXPNobodyHasIsNotRead() throws {
        let sessions = try CSVTable(data: Data("Session ID,Pregen Level,XP\n1234#1,31,1000\n1234#2,0,-1\n".utf8))
        let rows = SessionsFile.rows(in: sessions)
        #expect(rows.map(\.pregenLevel) == [.unreadable("31"), .unreadable("0")])
        #expect(rows.map(\.xp) == [.unreadable("1000"), .unreadable("-1")])
        let characters = try CSVTable(data: Data("Character,Starting Level,Starting Gold\n2001,0,-5\n".utf8))
        let row = try #require(CharactersFile.rows(in: characters).first)
        #expect(row.startingLevel == .unreadable("0"))
        #expect(row.startingGold == .unreadable("-5"))
    }

    /// No way into the app takes an amount below zero, and every column of amounts is written the same way. Should a
    /// record have one all the same, it is written as a text, and its line waits instead of changing anything.
    @Test func aNegativeAmountIsNeverWrittenAsANumber() throws {
        for currency in [Currency.gold, .credits] { #expect(Money.parse("-5", in: currency) == nil) }
        var settings = RecordFixture.settings
        settings[RecordFixture.valeria]?.wealth.purchases["p2"]?.unitPrice = -500
        let data = PurchasesFile.data(of: RecordFixture.roster(settings).characters)
        #expect(try #require(String(data: data, encoding: .utf8)).contains(",'-5,"))
        let row = try #require(PurchasesFile.rows(in: try CSVTable(data: data)).first { $0.purchaseID.value == "p2" })
        #expect(row.price == .unreadable("'-5"))
        #expect(row.restored(over: potion, in: .gold) == nil)
    }

    /// Any text of a stranger's file, such as an ID, is in the next backup.
    @Test func anImportedIDIsNeverWrittenAsAFormula() throws {
        let formula = "=HYPERLINK(\"https://example.com\")"
        var settings = RecordFixture.settings
        for id in settings.keys {
            for key in settings[id]?.wealth.purchases.keys.sorted() ?? [] {
                settings[id]?.wealth.purchases[key]?.itemID = formula
            }
        }
        let data = PurchasesFile.data(of: RecordFixture.roster(settings).characters)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("'=HYPERLINK"))
        #expect(text.replacingOccurrences(of: "'=HYPERLINK", with: "").contains("=HYPERLINK") == false)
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
