import ChronicleKeeperKit
import Foundation
import RecordFiles
import Testing

/// What is written and read again is what it was, for every field, also after a trip through a spreadsheet.
@Suite struct BackupRoundTripTests {
    private typealias Files = [String: Data]

    private static func files(of roster: CharacterRoster) -> Files {
        [
            CharactersFile.name: CharactersFile.data(of: roster.characters),
            SessionsFile.name: SessionsFile.data(of: roster.characters),
            PurchasesFile.name: PurchasesFile.data(of: roster.characters),
            SheetsFile.name: SheetsFile.data(of: roster.characters)
        ]
    }

    /// The settings that the files alone give for characters the player has added nothing to, or on top of `settings`.
    private static func restored(
        _ files: Files, to settings: [String: CharacterSettings] = [:]
    ) throws -> [String: CharacterSettings] {
        var settings = settings
        let currencies = [RecordFixture.valeria: Currency.gold, RecordFixture.zix: .credits]
        let table = { (name: String) in try CSVTable(data: try #require(files[name])) }
        func change(_ character: Cell<String>, _ body: (inout CharacterSettings, Currency) -> Void) throws {
            let id = try #require(character.value)
            body(&settings[id, default: CharacterSettings()], try #require(currencies[id]))
        }
        for row in CharactersFile.rows(in: try table(CharactersFile.name)) {
            try change(row.character) { row.restore(to: &$0, in: $1) }
        }
        for row in SessionsFile.rows(in: try table(SessionsFile.name)) {
            let key = try #require(row.sessionID.value)
            let session = RecordFixture.sessions.first { $0.keyWithinCharacter == key }
            try change(row.character) { row.restore(to: &$0, key: key, session: session, in: $1) }
        }
        for row in PurchasesFile.rows(in: try table(PurchasesFile.name)) {
            try change(row.character) { $0.wealth.add(row.backedUpPurchase(in: $1)!) }
        }
        for row in SheetsFile.rows(in: try table(SheetsFile.name)) {
            let key = try #require(row.sessionID.value)
            try change(row.character) { $0.wealth.sheetReadings[key] = row.reading(in: $1) }
        }
        return settings
    }

    @Test func everyFieldComesBack() throws {
        let files = Self.files(of: RecordFixture.roster(RecordFixture.settings))
        #expect(try Self.restored(files) == RecordFixture.settings)
    }

    @Test func aBackupRestoredRightAwayChangesNothing() throws {
        let files = Self.files(of: RecordFixture.roster(RecordFixture.settings))
        #expect(try Self.restored(files, to: RecordFixture.settings) == RecordFixture.settings)
    }

    /// A spreadsheet in a country with decimal commas writes semicolons, and takes the apostrophes for its own.
    @Test func aTripThroughASpreadsheetLosesNothing() throws {
        let files = Self.files(of: RecordFixture.roster(RecordFixture.settings))
        let numbers = ["Price", "Gold", "Earned Income", "Starting Gold", "XP"]
        let traveled = try files.mapValues { data in
            let rows = try CSVText.rows(in: data).map(\.cells)
            let isNumber = rows[0].map(numbers.contains)
            let changed = rows.map { cells in
                zip(cells, isNumber).map { cell, isNumber in
                    let text = isNumber ? cell.replacingOccurrences(of: ".", with: ",") : cell
                    return text.hasPrefix("'") ? String(text.dropFirst()) : text
                }
            }
            let quoted = changed.map { $0.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"" } }
            return Data(quoted.map { $0.joined(separator: ";") }.joined(separator: "\n").utf8)
        }
        #expect(try Self.restored(traveled) == RecordFixture.settings)
    }

    @Test func aValueChangedSinceGoesBackEvenToEmpty() throws {
        let files = Self.files(of: RecordFixture.roster(RecordFixture.settings))
        var since = RecordFixture.settings
        since[RecordFixture.valeria]?.wealth.purchases["p2"]?.soldAfter = "1234#3"
        since[RecordFixture.valeria]?.wealth.earned["1234#3"] = 999
        since[RecordFixture.valeria]?.wealth.chronicleNumbers["1234#1"] = 4
        #expect(try Self.restored(files, to: since) == RecordFixture.settings)
    }

    @Test func aCountedNumberIsWrittenAndNeverTakenForATypedOne() throws {
        let roster = RecordFixture.roster(RecordFixture.settings)
        let rows = SessionsFile.rows(in: try CSVTable(data: SessionsFile.data(of: roster.characters)))
        let mine = rows.filter { $0.character.value == RecordFixture.valeria }
        let byID = Dictionary(uniqueKeysWithValues: mine.map { ($0.sessionID.value ?? "", $0) })
        // The sheet that paizo.com doesn't list yet is a session too. The one it no longer lists has no number.
        #expect(Set(byID.keys) == ["1234#1", "1234#2", "1234#3", "unreported/abc", "99#7"])
        #expect(byID["99#7"]?.chronicle == .empty)
        #expect(byID["1234#2"]?.chronicleFrom == .value(.typed))
        #expect(byID["1234#2"]?.knownChronicle == .value(7))
        for id in ["1234#1", "1234#3", "unreported/abc"] {
            let row = try #require(byID[id])
            #expect(row.chronicle.value != nil)
            #expect(row.chronicleFrom == .value(.counted))
            #expect(row.knownChronicle == .empty)
        }
    }

    @Test func placesAreWrittenForPeopleToo() throws {
        let roster = RecordFixture.roster(RecordFixture.settings)
        let rows = PurchasesFile.rows(in: try CSVTable(data: PurchasesFile.data(of: roster.characters)))
        let potion = try #require(rows.first { $0.purchaseID.value == "p2" })
        #expect(potion.boughtAfter == .value(.adventure("6-02")))
        // The second time it was played, its number would mean the first: the day says which.
        let sword = try #require(rows.first { $0.purchaseID.value == "p1" })
        #expect(sword.soldAfter.value == CalendarDay(year: 2026, month: 12, day: 5).map(LedgerPlace.day))
        #expect(rows.first { $0.purchaseID.value == "p3" }?.soldAfter == .value(.start))
    }
}

/// Files that a player made by hand.
@Suite struct HandMadeFileTests {
    private func purchases(_ text: String, _ answers: FileAnswers = FileAnswers()) throws -> [PurchasesFile.Row] {
        PurchasesFile.rows(in: try CSVTable(data: Data(text.utf8)), answers: answers)
    }

    @Test func twoColumnsAreEnough() throws {
        let row = try #require(try purchases("Character,Item\n2001,Rope\n").first)
        #expect(row.character == .value("2001"))
        #expect(row.item == .value("Rope"))
        #expect(row.price == .missing)
        #expect(row.backedUpPurchase(in: .gold) == nil)
    }

    @Test(arguments: [
        ("3", LedgerPlace.chronicle(3)), ("#003", .chronicle(3)), ("#2-13", .adventure("2-13")),
        ("2-13", .adventure("2-13")), ("02-3", .adventure("2-03")), ("#6-02: The Lantern Fair", .adventure("6-02")),
        ("Q14", .adventure("Quest 14")), ("Q 22", .adventure("Quest 22")), ("B10", .adventure("Bounty 10")),
        ("quest 3", .adventure("Quest 3")), ("Start", .start)
    ])
    func placesAreReadAsPeopleWriteThem(text: String, place: LedgerPlace) throws {
        #expect(try purchases("Character,Item,Bought After\n2001,Rope,\(text)\n").first?.boughtAfter == .value(place))
    }

    @Test func aDayThatMeansTwoThingsIsSettledByItsColumnOrAsked() throws {
        let file = "Character,Item,Bought After\n1,Rope,2/4/2026\n"
        let april = CalendarDay(year: 2026, month: 4, day: 2).map(LedgerPlace.day)
        #expect(try purchases(file).first?.boughtAfter == .ambiguous("2/4/2026"))
        #expect(try purchases(file + "1,Oil,14/2/2026\n").first?.boughtAfter.value == april)
        #expect(try purchases(file, FileAnswers(dayOrder: .dayFirst)).first?.boughtAfter.value == april)
    }

    @Test func moneyIsReadWithItsUnitAndNeverGuessed() throws {
        let rows = try purchases("Character,Item,Price\n1,A,13.70gp\n1,B,\"1,234\"\n1,C,a lot\n1,D,0.001\n")
        #expect(rows[0].price.value?.copper(in: .gold) == 1370)
        #expect(rows[1].price.value?.copper(in: .gold) == 123_400)
        #expect(rows[2].price == .unreadable("a lot"))
        #expect(rows[3].price.value?.copper(in: .gold) == nil)
        #expect(try purchases("Character,Item,Price\n1,B,\"1,234\"\n").first?.price == .ambiguous("1,234"))
    }

    @Test func goldAloneChangesNothingElse() throws {
        let table = try CSVTable(data: Data("Character,Date,Scenario,Gold\n2001,2026-10-03,#6-02,20\n".utf8))
        let row = try #require(SessionsFile.rows(in: table).first)
        #expect(row.scenario == .value("6-02"))
        var settings = try #require(RecordFixture.settings[RecordFixture.valeria])
        var expected = settings
        expected.wealth.earned["1234#1"] = 2000
        row.restore(to: &settings, key: "1234#1", session: RecordFixture.sessions[0], in: .gold)
        #expect(settings == expected)
    }

    @Test(arguments: ["1 to 4", "1-4", "1 – 4"])
    func levelsAreReadAsPeopleWriteThem(text: String) throws {
        let table = try CSVTable(data: Data("Session ID,Levels\n1234#1,\(text)\n".utf8))
        #expect(SheetsFile.rows(in: table).first?.reading(in: .gold).levels == LevelRange(lowest: 1, highest: 4))
    }

    @Test func aHandMadeNumberIsATypedOne() throws {
        let rows = { (text: String) in SessionsFile.rows(in: try CSVTable(data: Data(text.utf8))) }
        #expect(try rows("Chronicle\n5\n").first?.knownChronicle == .value(5))
        #expect(try rows("Chronicle\n1000\n").first?.knownChronicle == .unreadable("1000"))
        #expect(try rows("Chronicle,Chronicle From\n5,Sheet\n").first?.knownChronicle == .value(5))
        #expect(try rows("Chronicle,Chronicle From\n5,dreamed\n").first?.knownChronicle == .unreadable("dreamed"))
    }
}
