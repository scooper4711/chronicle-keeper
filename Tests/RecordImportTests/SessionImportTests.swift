import ChronicleKeeperKit
import RecordImport
import Testing

@Suite struct SessionImportTests {
    private var trip = ImportTrip()

    private func sessions(_ lines: String, headings: String = "Character,Date,Scenario,Gold") -> ImportFile {
        ImportFixture.file(headings + "\n" + lines)
    }

    @Test func aSinglePlayIsMeantWhateverTheDate() {
        let preview = trip.preview(sessions("2001,2026-01-01,#6-05,13.7"))
        #expect(preview.outcomes == [.fills(["Gold"])])
        #expect(preview.changes.first?.sessions.map(\.session.keyWithinCharacter) == ["1234#2"])
        #expect(preview.changes.first?.sessions.map(\.earned) == [1370])
    }

    @Test func ofSeveralPlaysTheNearestDayIsMeantAndATieIsAsked() {
        var trip = trip
        let near = trip.preview(sessions("2001,2026-12-01,#6-02,1\n2001,2026-10-04,#6-02,2"))
        #expect(near.changes.first?.sessions.map(\.session.keyWithinCharacter) == ["1234#3", "1234#1"])
        // October 3 and December 5 are 63 days apart across the end of summer time, so make them 62.
        let third = ImportFixture.session(
            "#6-02: The Lantern Fair", number: 8, day: "2026-10-05", of: ImportFixture.summaries[0])
        trip.record = ImportFixture.record(sessions: ImportFixture.sessions + [third])
        let file = sessions("2001,2026-10-04,#6-02,1")
        #expect(trip.preview(file).outcomes == [.waits(.severalSessions(keys: ["1234#3", "1234#8", "1234#1"]))])
        trip.answer(2, of: file) { $0.session = "1234#8" }
        #expect(trip.preview(file).changes.first?.sessions.map(\.session.keyWithinCharacter) == ["1234#8"])
        #expect(trip.preview(sessions("2001,,#6-02,1")).waiting.count == 1)
    }

    @Test func twoLinesForOneSessionAreAsked() {
        var trip = trip
        let file = sessions("""
            2001,2026-11-14,#6-05,1
            2001,2026-12-31,#6-05,2
            2001,2026-12-30,#7-01,3
            2001,2026-12-31,#7-01,3
            """)
        #expect(trip.preview(file).waiting.count == 4)
        trip.answer(3, of: file) { $0.isAnother = true }
        trip.answer(5, of: file) { $0.isLeftOut = true }
        #expect(trip.preview(file).outcomes == [.fills(["Gold"]), .adds, .adds, .leftOut])
    }

    @Test func aSessionNobodyReportedIsAddedLikeAChronicleSheets() throws {
        let file = sessions("2001,2026-12-31,7-1,4,A. Gamemaster", headings: "Character,Date,Scenario,Gold,GM")
        let preview = trip.preview(file)
        #expect(preview.outcomes == [.adds])
        #expect(preview.line(2)?.notes == [.notTaken(heading: "GM", text: "A. Gamemaster")])
        let change = try #require(preview.changes.first?.sessions.first)
        #expect(change.session.keyWithinCharacter == "unreported/import-\(file.id)-0000002")
        #expect(change.reading?.code == "7-01")
        #expect(change.reading?.playedOn == "2026-12-31")
        #expect(change.reading?.addedAt == ImportFixture.now)
    }

    @Test func aLineWithoutAnAdventuresNumberIsFoundByTitleOrAsked() {
        var trip = trip
        let headings = "Character,Date,Scenario,Title,Gold"
        let named = trip.preview(sessions("2001,,,Crown of the made-up king,1", headings: headings))
        #expect(named.outcomes == [.fills(["Gold"])])
        let file = sessions("2001,2026-12-31,BBox,,1", headings: headings)
        #expect(trip.preview(file).outcomes == [.waits(.needsAdventure(text: "BBox"))])
        trip.answer(2, of: file) { $0.adventure = "#7-01" }
        #expect(trip.preview(file).outcomes == [.adds])
    }

    @Test func seasonZeroIsNoAdventureAndANewSessionNeedsADay() {
        let preview = trip.preview(sessions("2001,2026-01-01,#0-01,1\n2001,,#7-01,1\n2001,soon,#7-02,1"))
        #expect(preview.outcomes == [
            .refused(.noAdventure), .waits(.missing(heading: "Date")),
            .waits(.unreadable(heading: "Date", text: "soon"))
        ])
    }

    @Test func anIDCountsOnlyWhenTheCharacterHasIt() {
        let headings = "Character,Scenario,Gold,Session ID"
        let preview = trip.preview(sessions(
            "2001,,1,1234#3\n2001,#6-05,1,99#9\n2001,#6-05,1,1234#1", headings: headings))
        #expect(preview.outcomes == [
            .fills(["Gold"]), .fills(["Gold"]), .waits(.differsFromID(heading: "Scenario"))
        ])
        #expect(preview.line(3)?.notes == [.unknownID(heading: "Session ID")])
        #expect(preview.changes.first?.sessions.map(\.session.keyWithinCharacter) == ["1234#3", "1234#2"])
    }

    @Test func whatThePlayerHasStays() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.earned = ["1234#2": 500]
        trip.record.settings[ImportFixture.valeria]?.wealth.earnedIncome = ["1234#2": 20]
        let preview = trip.write(sessions(
            "2001,#6-05,9,0.2,3,yes,7,held",
            headings: "Character,Scenario,Gold,Earned Income,Chronicle,Replay,Pregen Level,Credit Applied"))
        #expect(preview.outcomes == [.fills(["Chronicle", "Replay", "Pregen Level", "Credit Applied"])])
        #expect(preview.line(2)?.notes == [.keeps(heading: "Gold")])
        #expect(trip.wealth().earned == ["1234#2": 500])
        #expect(trip.wealth().chronicleNumbers == ["1234#2": 3])
        #expect(trip.wealth().pregenLevels == ["1234#2": 7])
        #expect(trip.wealth().creditTimings == ["1234#2": "held"])
    }

    @Test func nothingNewIsNothingToWrite() {
        let preview = trip.preview(sessions("2001,,#6-05,"))
        #expect(preview.outcomes == [.isThere])
        #expect(preview.changes.isEmpty)
    }

    @Test func wordsAndNumbersNobodyKnowsAreNamedAndNotTaken() {
        let preview = trip.preview(sessions(
            "2001,#6-05,7,guessed,sometime\n2002,#6-02,8,counted,", headings:
                "Character,Scenario,Chronicle,Chronicle From,Credit Applied"))
        #expect(preview.outcomes == [.isThere, .isThere])
        #expect(preview.line(2)?.notes == [
            .notTaken(heading: "Chronicle From", text: "guessed"),
            .notTaken(heading: "Credit Applied", text: "sometime")
        ])
    }

    @Test func oneNumberCannotBeTwoChronicles() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.chronicleNumbers = ["1234#1": 9]
        let preview = trip.preview(sessions(
            "2001,#6-05,4\n2001,Crown,4\n2001,#7-01,9", headings: "Character,Scenario,Chronicle"))
        #expect(preview.line(2)?.outcome == .fills(["Chronicle"]))
        let titled = trip.preview(sessions(
            "2001,2026-11-14,#6-05,,4\n2001,2026-12-12,,Crown of the Made-Up King,4\n2001,2026-12-30,#7-01,,9",
            headings: "Character,Date,Scenario,Title,Chronicle"))
        #expect(titled.outcomes == [
            .waits(.sameNumberTwice(number: 4)), .waits(.sameNumberTwice(number: 4)),
            .waits(.numberTaken(number: 9, key: "1234#1"))
        ])
    }

    @Test func experienceIsKeptOnlyWhereItDiffers() {
        var trip = trip
        let headings = "Character,Scenario,XP,Track"
        #expect(trip.preview(sessions("2001,#6-05,4,Normal", headings: headings)).outcomes == [.isThere])
        #expect(trip.preview(sessions("2001,#6-05,2,Slow", headings: headings)).outcomes == [.fills(["Track"])])
        let odd = trip.write(sessions("2001,#6-05,3,slow", headings: headings))
        #expect(odd.outcomes == [.fills(["Track", "XP"])])
        let overrides = trip.record.settings[ImportFixture.valeria]?.overrides
        #expect(overrides?["1234#2"] == SessionOverride(track: .slow, xp: 3))
        let later = trip.preview(sessions("2001,#6-05,1,Normal", headings: headings))
        #expect(later.line(2)?.notes == [.keeps(heading: "Track"), .keeps(heading: "XP")])
        #expect(later.changes.isEmpty)
    }

    /// A typed XP sets aside what the sheet says, its track too, so the track has to be written with it.
    @Test func aTrackTheSheetGaveIsKeptBesideAnotherXP() {
        var trip = trip
        var reading = SheetReading()
        reading.xp = 2
        trip.record.settings[ImportFixture.valeria]?.wealth.sheetReadings = ["1234#2": reading]
        let preview = trip.write(sessions("2001,#6-05,3,Slow", headings: "Character,Scenario,XP,Track"))
        #expect(preview.outcomes == [.fills(["XP", "Track"])])
        let overrides = trip.record.settings[ImportFixture.valeria]?.overrides
        #expect(overrides?["1234#2"] == SessionOverride(track: .slow, xp: 3))
    }

    @Test func goldOfACampaignWithoutALedgerIsNotTaken() {
        let preview = trip.preview(sessions("701,2026-09-01,#3-01,500"))
        #expect(preview.outcomes == [.isThere])
        #expect(preview.line(2)?.notes == [.notTaken(heading: "Gold", text: "500")])
    }

    @Test func anAmountTheCurrencyCannotPayWaits() {
        let preview = trip.preview(sessions("7001,2026-12-06,#1-02,0.05"))
        #expect(preview.outcomes == [.waits(.unreadable(heading: "Gold", text: "0.05"))])
    }
}
