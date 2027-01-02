import ChronicleKeeperKit
import RecordImport
import Testing

/// Imports one after the other, and the report that comes later.
@Suite struct TwoImportsTests {
    private let purchases = ImportFixture.file("""
        Character,Item,Price,Bought After,Sold After
        2001,Healing Potion (Minor),,#6-02,
        2001,Healing Potion (Minor),,#6-02,
        2001,Longsword,,,#6-05
        """)
    private let sessions = ImportFixture.file("""
        Character,Date,Scenario,Gold,Chronicle
        2001,2026-10-03,#6-02,13.7,5
        2001,2026-12-31,#7-01,20,
        """)

    @Test func theOrderOfTheFilesDoesNotMatter() {
        var (oneByOne, other, together) = (ImportTrip(), ImportTrip(), ImportTrip())
        oneByOne.write(purchases)
        oneByOne.write(sessions)
        other.write(sessions)
        other.write(purchases)
        together.write(purchases, sessions)
        #expect(oneByOne.record.settings == together.record.settings)
        #expect(other.record.settings == together.record.settings)
        #expect(together.wealth().purchases.count == 3)
        #expect(together.preview(purchases, sessions).changes.isEmpty)
    }

    /// The numbers and sessions of a sessions.csv are there for the purchases beside it, wherever it is in the list.
    @Test func sessionsAreReadFirst() {
        let bought = ImportFixture.file("Character,Item,Bought After\n2001,Longsword,5\n2001,Longsword,#7-01")
        let preview = ImportTrip().preview(bought, sessions)
        #expect(preview.numbers.isEmpty)
        #expect(preview.added.map(\.boughtAfter) == ["1234#1", "unreported/import-\(sessions.id)-0000003"])
        #expect(preview.lines.map(\.file) == [bought.id, bought.id, sessions.id, sessions.id])
    }

    /// People download the same table twice, and choose both.
    @Test func aNewerCopyBesideTheOldOneDoublesNothing() {
        let newer = ImportFixture.file("""
            Character,Item,Price,Bought After,Sold After
            2001,Healing Potion (Minor),,#6-02,
            2001,Healing Potion (Minor),,#6-02,#6-05
            2001,Longsword,,,#6-05
            2001,Healing Potion (Lesser),,4,
            """)
        let more = ImportFixture.file("Character,Date,Scenario,Gold\n2001,2026-12-31,#7-01,20\n2001,,#6-05,3")
        let counted = ImportFixture.file("Character,Item,Bought After\n2001,Candle (10),6\n2001,Candle (10),7")
        let also = ImportFixture.file("Character,Item,Bought After\n2001,Odd Ring,1\n2001,Candle (10),8")
        var (together, oneByOne) = (ImportTrip(), ImportTrip())
        let preview = together.write(purchases, sessions, newer, more, counted, also)
        for file in [sessions, more, purchases, newer, counted, also] { oneByOne.write(file) }
        #expect(together.record.settings == oneByOne.record.settings)
        #expect(together.wealth().purchases.count == 3)
        #expect(preview.added.count { $0.soldAfter == "1234#2" } == 2)
        #expect(preview.changes.flatMap(\.filled).isEmpty)
        #expect(preview.numbers.map(\.lines) == [3])
        #expect(preview.numbers.first?.numbers.map(\.number) == [6, 7, 8])
    }

    /// A number that comes to mean another adventure doesn't double the purchase.
    @Test func aMovedNumberIsAskedAbout() {
        var trip = ImportTrip()
        let bought = ImportFixture.file("Character,Item,Bought After\n2001,Longsword,2")
        trip.answers.numbers = [ImportFixture.valeria: [2: "1234#2"]]
        trip.write(bought)
        trip.write(ImportFixture.file("Character,Scenario,Date,Chronicle\n2001,#6-02,2026-10-03,2"))
        #expect(trip.preview(bought).outcomes == [.isThere])
        let again = ImportFixture.file("Character,Item,Bought After\n2001,longsword,2")
        guard case .waits(.atAnotherPlace(let place)) = trip.preview(again).outcomes.first else {
            Issue.record("It isn't asked about")
            return
        }
        #expect(place.key == "1234#2")
    }

    @Test func aReportedSessionWithASheetGetsTheGold() {
        var trip = ImportTrip()
        trip.record.settings[ImportFixture.valeria]?.wealth.sheetReadings = ["1234#2": SheetReading()]
        let preview = trip.write(ImportFixture.file("Character,Date,Scenario,Gold\n2001,2026-11-30,#6-05,8"))
        #expect(preview.outcomes == [.fills(["Gold"])])
        #expect(trip.wealth().earned == ["1234#2": 800])
    }

    /// The sheet matcher finds an imported session's report as it finds a chronicle sheet's (R1.15).
    @Test func theReportTakesOverTheImportedSession() {
        var trip = ImportTrip()
        trip.write(sessions)
        let report = ImportFixture.session(
            "#7-01: Made Up", number: 9, day: "2026-12-30", of: ImportFixture.summaries[0])
        trip.record = ImportFixture.record(trip.record.settings, sessions: ImportFixture.sessions + [report])
        let roster = CharacterRoster(
            summaries: ImportFixture.summaries, sessions: ImportFixture.sessions + [report],
            settings: trip.record.settings)
        let matcher = PendingSheetMatcher(characters: roster.characters) { _, _ in false }
        #expect(matcher.adoptions.map(\.session.keyWithinCharacter) == ["1234#9"])
        // Before it is matched, the file's line stays with the session it made.
        #expect(trip.preview(sessions).changes.isEmpty)
    }

    @Test func theSamePreviewComesOutEachTime() {
        #expect(ImportTrip().preview(purchases, sessions) == ImportTrip().preview(purchases, sessions))
    }
}
