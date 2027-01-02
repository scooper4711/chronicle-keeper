import ChronicleKeeperKit
import RecordImport
import Testing

@Suite struct PlaceTests {
    private var trip = ImportTrip()

    private func places(_ bought: String, _ sold: String = "", ids: String = ",") -> ImportFile {
        ImportFixture.file(
            "Character,Item,Bought After,Sold After,Bought After ID,Sold After ID\n"
                + "2001,Longsword,\(bought),\(sold),\(ids)")
    }

    private func report(_ bought: String, _ sold: String = "", ids: String = ",") -> LineReport? {
        trip.preview(places(bought, sold, ids: ids)).line(2)
    }

    @Test func aScenarioMeansItsFirstPlayAndForASaleTheFirstAfterThePurchase() {
        #expect(report("#6-02")?.boughtAfter?.key == "1234#1")
        #expect(report("#6-05", "#6-02")?.soldAfter?.key == "1234#3")
        #expect(report("", "#6-02")?.soldAfter?.key == "1234#1")
        #expect(report("#6-99")?.outcome == .waits(.notPlayed(adventure: "6-99")))
    }

    @Test func aSaleNeverComesBeforeThePurchase() {
        #expect(report("2026-12-31", "#6-05")?.outcome == .waits(.soldBeforeBought))
        #expect(report("#6-05", "2026-10-31")?.outcome == .waits(.soldBeforeBought))
        #expect(report("#6-05", "start")?.outcome == .waits(.soldBeforeBought))
        #expect(report("start", "start")?.soldAfter?.key == "")
    }

    @Test func aDayMeansTheLastAdventureUpToIt() {
        let landing = report("2026-11-20")?.boughtAfter
        #expect(landing?.key == "1234#2")
        #expect(landing?.title == "#6-05: Ashes Over Highhelm")
        #expect(landing?.day == "2026-11-14" && landing?.upTo == "2026-11-20")
        #expect(report("2026-11-14")?.boughtAfter?.key == "1234#2")
        #expect(report("2026-09-01")?.boughtAfter?.key == "")
    }

    @Test func aRepeatThatDoesNotCountTakesNothing() {
        var trip = trip
        trip.record.settings = [:]
        let file = places("#6-05", "#6-02")
        #expect(trip.preview(file).outcomes == [.waits(.soldBeforeBought)])
        #expect(trip.preview(places("2026-12-06")).line(2)?.boughtAfter?.key == "1234#2")
        let named = places("2026-12-05", ids: "1234#3,")
        #expect(trip.preview(named).outcomes == [.waits(.doesNotCount(title: "#6-02: The Lantern Fair"))])
    }

    @Test func aColumnAndItsIDMustAgree() {
        #expect(report("#6-02", ids: "1234#1,")?.outcome == .adds)
        #expect(report("", ids: "1234#3,")?.boughtAfter?.key == "1234#3")
        #expect(report("2026-12-05", ids: "1234#3,")?.boughtAfter?.upTo == nil)
        #expect(report("#6-02", ids: "1234#2,")?.outcome == .waits(.differsFromID(heading: "Bought After")))
        #expect(report("start", "#6-05", ids: "START,1234#2")?.outcome == .adds)
        #expect(report("2", ids: "1234#2,")?.outcome == .adds, "The ID says which one, so the number isn't asked about")
    }

    @Test func anUnknownIDFallsBackToTheReadableColumn() {
        let known = report("#6-05", ids: "99#9,")
        #expect(known?.boughtAfter?.key == "1234#2")
        #expect(known?.notes == [.unknownID(heading: "Bought After ID"), .listPrice]
            || known?.notes == [.listPrice, .unknownID(heading: "Bought After ID")])
        #expect(report("", ids: "99#9,")?.outcome == .waits(.placeUnknown(heading: "Bought After")))
        #expect(report("", "", ids: ",99#9")?.outcome == .waits(.placeUnknown(heading: "Sold After")))
    }

    @Test func anAnswerNamesThePlace() {
        var trip = trip
        let file = places("somewhere", "later")
        #expect(trip.preview(file).outcomes == [.waits(.unreadable(heading: "Bought After", text: "somewhere"))])
        trip.answer(2, of: file) { $0.boughtAfter = "1234#2" }
        #expect(trip.preview(file).outcomes == [.waits(.unreadable(heading: "Sold After", text: "later"))])
        trip.answer(2, of: file) { $0.soldAfter = "1234#4" }
        #expect(trip.preview(file).added.first?.soldAfter == "1234#4")
        trip.answer(2, of: file) { $0.soldAfter = "gone#1" }
        #expect(trip.preview(file).waiting.count == 1)
    }

    @Test func aCountedNumberIsConfirmedOnceForACharacter() {
        var trip = trip
        let file = ImportFixture.file("""
            Character,Item,Bought After,Sold After
            2001,Longsword,2,
            2001,Candle (10),#001,3
            2001,Longsword,#6-05,
            2001,Longsword,9,
            """)
        let open = trip.preview(file)
        #expect(open.outcomes == [
            .waits(.countedNumber), .waits(.countedNumber), .adds, .waits(.noSuchChronicle(number: 9, last: 4))
        ])
        #expect(open.numbers.map(\.lines) == [2])
        #expect(open.numbers.first?.numbers.map(\.number) == [1, 2, 3])
        #expect(open.numbers.first?.numbers.map(\.session.title).last == "#6-02: The Lantern Fair")
        trip.answers.numbers = [ImportFixture.valeria: [1: "1234#1", 2: "1234#2", 3: "1234#3"]]
        #expect(trip.preview(file).added.count == 3)
        #expect(trip.preview(file).numbers.isEmpty)
        // An older session turns up: every number means another session now, so the question comes back.
        let older = ImportFixture.session(
            "#6-01: Made Up", number: 9, day: "2026-09-01", of: ImportFixture.summaries[0])
        trip.record = ImportFixture.record(sessions: ImportFixture.sessions + [older])
        #expect(trip.preview(file).added.count == 1)
        #expect(trip.preview(file).numbers.first?.numbers.map(\.session.key) == ["1234#9", "1234#1", "1234#2"])
    }

    @Test func aNumberSomebodyKnowsIsNotAskedAbout() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.chronicleNumbers = ["1234#2": 7, "1234#4": 7]
        #expect(trip.preview(places("7")).outcomes == [.waits(.severalChronicles(number: 7))])
        trip.record.settings[ImportFixture.valeria]?.wealth.chronicleNumbers["1234#4"] = nil
        #expect(trip.preview(places("7")).line(2)?.boughtAfter?.key == "1234#2")
    }
}
