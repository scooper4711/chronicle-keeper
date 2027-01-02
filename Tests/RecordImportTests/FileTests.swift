import Foundation
import RecordFiles
import RecordImport
import Testing

@Suite struct FileTests {
    private let trip = ImportTrip()

    private func states(_ texts: String...) -> [FileReport.State] {
        trip.preview(texts.map { ImportFixture.file($0) }).files.map(\.state)
    }

    @Test func theHeadingsAloneSayWhatAFileIs() {
        #expect(states("item,Character\nRope,2001") == [.read(.purchases)])
        #expect(states("Character,Date,Scenario,Gold\n") == [.read(.sessions)])
        #expect(states("Character,Starting Gold\n") == [.notImported(.characters)])
        #expect(states("Character,Session ID,Scenario,Gold,Cleared Warnings\n") == [.notImported(.sheets)])
        #expect(states("Format,App,Version\n1,x,1") == [.notImported(.backup)])
        #expect(states("One,Two\n1,2") == [.unclear(fits: [])])
        #expect(states("Character,Item,Scenario\n2001,Rope,#6-02") == [.unclear(fits: [.purchases, .sessions])])
        #expect(states("Item,Price\nRope,1") == [.lacksColumn("Character")])
    }

    @Test func aFileThatCannotBeReadSaysWhy() {
        let latin = ImportFile(name: "a.csv", data: Data([0x49, 0x74, 0xE6, 0x0A]))
        #expect(trip.preview(latin).files.map(\.state) == [.notUnicode])
        #expect(states("Character,Item\n2001,\"Rope") == [.openQuote(line: 2)])
        #expect(states("") == [.empty])
        #expect(states("Item,Item\n") == [.headingTwice("Item")])
    }

    @Test func anAnswerSaysWhatAnUnclearFileIs() {
        var trip = trip
        let file = ImportFixture.file("Character,Item,Scenario,Shop\n2001,Longsword,#6-02,Sandpoint")
        trip.answers.files[file.id] = ImportFileAnswers(kind: .purchases)
        let preview = trip.preview(file)
        #expect(preview.files.first?.state == .read(.purchases))
        #expect(preview.files.first?.unknownHeadings == ["Scenario", "Shop"])
        #expect(preview.outcomes == [.adds])
    }

    @Test func theSameBytesAreReadOnce() {
        let text = "Character,Item\n2001,Longsword"
        let preview = trip.preview(
            ImportFixture.file(text, named: "one.csv"), ImportFixture.file(text, named: "two.csv"))
        #expect(preview.files.map(\.state) == [.read(.purchases), .sameAs(name: "one.csv")])
        #expect(preview.added.count == 1)
    }

    @Test func aFileThatMeansTwoThingsIsAskedAboutOnce() {
        var trip = trip
        let file = ImportFixture.file("""
            Character,Item,Price,Bought After
            2001,Rope,"1,234",11/12/2026
            2001,Hook,"2,345",
            """)
        let open = trip.preview(file)
        #expect(open.files.first?.questions == [.dayOrder, .decimalMark])
        #expect(open.line(3)?.outcome == .waits(.settledByFile(heading: "Price", text: "2,345")))
        trip.answers.files[file.id] = ImportFileAnswers(
            reading: FileAnswers(decimalMark: .comma, dayOrder: .dayFirst))
        let settled = trip.preview(file)
        #expect(settled.files.first?.questions == [])
        #expect(settled.outcomes == [.waits(.unreadable(heading: "Price", text: "1,234")), .waits(
            .unreadable(heading: "Price", text: "2,345"))])
        trip.answers.files[file.id]?.reading.decimalMark = .point
        #expect(trip.preview(file).added.map(\.unitPrice) == [123_400, 234_500])
        #expect(trip.preview(file).line(2)?.boughtAfter?.key == "1234#3", "11/12 is December 11")
    }

    @Test func tooMuchIsRefusedBeforeItIsRead() {
        #expect(ImportLimits.refusal(ofSizes: [("a", 4_000_000)]) == nil)
        #expect(ImportLimits.refusal(ofSizes: [("a", 1), ("b", 4_000_001)])
            == .fileTooLarge(name: "b", limit: 4_000_000))
        #expect(ImportLimits.refusal(ofSizes: Array(repeating: ("a", 4_000_000), count: 6))
            == .tooLargeTogether(limit: 20_000_000))
        let preview = trip.preview((0...50).map { ImportFixture.file("Character,Item\n2001,Rope \($0)") })
        #expect(preview.refusal == .tooManyFiles(count: 51, limit: 50))
        #expect(preview.files.isEmpty && preview.lines.isEmpty && preview.changes.isEmpty)
    }

    @Test func aCharacterTakesNoMoreThanTheCap() {
        let lines = (1...ImportLimits.perCharacter).map { "2001,Rope \($0),1\n" }.joined()
        let full = ImportFixture.file("Character,Item,Price\n" + lines)
        let over = ImportFixture.file("Character,Item,Price\n2002,Rope,1\n2001,Net,1\n" + lines)
        let refused = LineOutcome.refused(.tooManyForCharacter(limit: 2_000))
        #expect(trip.preview(full).added.count == 2_000)
        #expect(trip.preview(over).count(of: refused) == 2_001)
        #expect(trip.preview(over).added.map(\.name) == ["Rope"])
        var trip = trip
        trip.write(full)
        #expect(trip.preview(ImportFixture.file("Character,Item,Price\n2001,Net,1")).outcomes == [refused])
        let plays = (1...ImportLimits.perCharacter).map { "2001,2026-01-01,#7-\($0)\n" }.joined()
        #expect(trip.preview(ImportFixture.file("Character,Date,Scenario\n" + plays)).count(of: refused) == 4)
    }

    /// iCloud takes 1,000,000 bytes for a record, and the ledger shares it with the character's settings.
    @Test func aFullLedgerFitsTheRecordInICloud() throws {
        let lines = (1...ImportLimits.perCharacter).map { _ in "2001,Healing Potion (Moderate),50,,#6-02,#6-05\n" }
        var trip = trip
        trip.write(ImportFixture.file("Character,Item,Price,Quantity,Bought After,Sold After\n" + lines.joined()))
        let bytes = try JSONEncoder().encode(trip.wealth()).count
        #expect(trip.wealth().purchases.count == ImportLimits.perCharacter)
        #expect(bytes < 700_000, "\(bytes) bytes")
    }

    @Test func answersCanBeSaved() throws {
        var trip = trip
        let file = ImportFixture.file("x")
        trip.answer(3, of: file) { $0.price = 50 }
        trip.answers.files[file.id]?.reading = FileAnswers(decimalMark: .comma, dayOrder: .monthFirst)
        trip.answers.numbers = ["123456-2001": [3: "1234#1"]]
        let data = try JSONEncoder().encode(trip.answers)
        #expect(try JSONDecoder().decode(ImportAnswers.self, from: data) == trip.answers)
    }
}

@Suite struct CharacterTests {
    private func outcome(_ character: String) -> LineOutcome? {
        ImportTrip().preview(ImportFixture.file("Character,Item\n\(character),Longsword")).outcomes.first
    }

    @Test(arguments: ["123456-2001", "123456–2001", "2001", "valeria  STONEBROOK"])
    func aCharacterIsFoundByNumberOrName(text: String) {
        #expect(outcome(text) == .adds)
    }

    @Test func whatFitsNoneOrTwoWaits() {
        #expect(outcome("Pip Underbough") == .waits(.severalCharacters(text: "Pip Underbough")))
        #expect(outcome("Nobody") == .waits(.unknownCharacter(text: "Nobody")))
        #expect(outcome("123456-2009") == .waits(.unknownCharacter(text: "123456-2009")))
        #expect(outcome("") == .waits(.missing(heading: "Character")))
    }

    @Test func anotherPlayersNumberIsRefusedWhateverTheAnswer() {
        var trip = ImportTrip()
        let file = ImportFixture.file("Character,Item\n654321-2001,Longsword\nPip Underbough,Longsword")
        trip.answers.files[file.id] = ImportFileAnswers(
            characters: ["654321-2001": ImportFixture.valeria, "Pip Underbough": ImportFixture.pip])
        let preview = trip.preview(file)
        #expect(preview.outcomes == [.refused(.anotherPlayer(number: "654321-2001")), .adds])
        #expect(preview.changes.map(\.character) == [ImportFixture.pip])
    }
}
