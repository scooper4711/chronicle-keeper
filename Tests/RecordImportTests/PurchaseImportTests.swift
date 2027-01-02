import ChronicleKeeperKit
import RecordImport
import Testing

@Suite struct PurchaseImportTests {
    private var trip = ImportTrip()

    private func purchases(
        _ lines: String, headings: String = "Character,Item,Price,Quantity,Bought After"
    ) -> ImportFile {
        ImportFixture.file(headings + "\n" + lines)
    }

    @Test(arguments: ["Healing Potion (Minor)", "minor  healing potion", "Healing Potion(minor)"])
    func aListedItemGetsWhatTheLineLeavesOut(name: String) {
        let preview = trip.preview(purchases("2001,\(name),,2,"))
        #expect(preview.line(2)?.notes == [.listPrice])
        let purchase = preview.added.first
        #expect(purchase?.name == "Healing Potion (Minor)")
        #expect(purchase?.itemID == "potion1")
        #expect([purchase?.unitPrice, purchase?.level, purchase?.quantity] == [400, 1, 2])
        #expect(purchase?.addedAt == ImportFixture.now)
    }

    @Test func whatTheLineSaysBeatsTheList() {
        let preview = trip.preview(purchases(
            "2001,Wanderer's Staff,120,6,Rare", headings: "Character,Item,Price,Level,Rarity"))
        #expect(preview.line(2)?.notes == [])
        #expect(preview.added.map(\.unitPrice) == [12_000])
        #expect(preview.added.map(\.level) == [6])
        #expect(preview.added.map(\.rarity) == [.rare])
    }

    @Test func anItemOfOnesOwnNeedsAPrice() {
        var trip = trip
        let file = purchases("2001,Grandmother's Locket,,,\n2001,Odd Ring,5,,\n2001,Laser Pistol,,,")
        let preview = trip.preview(file)
        #expect(preview.outcomes == [.waits(.needsPrice), .adds, .waits(.needsPrice)])
        #expect(preview.line(3)?.notes == [.notInList, .noLevelOrRarity])
        trip.answer(2, of: file) { $0.price = 250 }
        trip.answer(4, of: file) { $0.price = .max }
        #expect(trip.preview(file).added.map(\.unitPrice) == [250, 500])
        #expect(trip.preview(file).line(4)?.outcome == .waits(.needsPrice))
    }

    @Test func aPriceForSeveralIsNotGuessedAt() {
        let preview = trip.preview(purchases("2001,Candle,,20,\n2001,Candle (10),,2,\n2001,Candle,0.01,20,"))
        #expect(preview.outcomes == [.waits(.priceIsForSeveral(count: 10)), .adds, .adds])
        #expect(preview.added.map(\.name) == ["Candle (10)", "Candle"])
    }

    @Test func anItemIDFindsItsItemUnderAnotherName() {
        let preview = trip.preview(purchases(
            "2001,My Trusty Blade,sword\n7001,Longsword,sword", headings: "Character,Item,Item ID"))
        #expect(preview.added.map(\.itemID) == ["sword"])
        #expect(preview.added.map(\.name) == ["Longsword"])
        #expect(preview.line(3)?.outcome == .waits(.needsPrice))
    }

    @Test func aLineThatCannotBeReadKeepsItsText() {
        let preview = trip.preview(purchases("2001,Rope,a lot,,\n2001,,1,,\n701,Rope,1,,"))
        #expect(preview.outcomes == [
            .waits(.unreadable(heading: "Price", text: "a lot")), .waits(.missing(heading: "Item")),
            .refused(.noLedger)
        ])
    }

    @Test func aPurchaseFoundByItsIDKeepsItsValuesAndThePreviewNamesThem() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.add(
            Purchase(id: "typed", name: "Odd Trinket", level: 2, unitPrice: 400, quantity: 2))
        let before = trip.wealth()
        let headings = "Character,Item,Price,Quantity,Bought After,Level,Rarity,Purchase ID"
        let preview = trip.write(purchases("2001,Odd Bauble,5,3,#6-05,4,Rare,typed", headings: headings))
        #expect(preview.outcomes == [.isThere])
        #expect(preview.line(2)?.notes == ["Item", "Price", "Quantity", "Bought After", "Level", "Rarity"]
            .map { .keeps(heading: $0) })
        #expect(trip.wealth() == before)
        // An empty cell says nothing, and so does the same value.
        let same = trip.preview(purchases("2001,odd  trinket,4,,,,,typed", headings: headings))
        #expect(same.outcomes == [.isThere] && same.line(2)?.notes == [])
    }

    /// A row copied in the spreadsheet to add another purchase keeps the ID. Which one came first must not matter.
    @Test(arguments: [true, false]) func twoLinesWithOnePurchaseIDWait(isCopyFirst: Bool) {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.add(
            Purchase(id: "typed", name: "Odd Trinket", unitPrice: 400))
        let (original, copy) = ("2001,Odd Trinket,4,typed", "2001,Odd Bauble,5,typed")
        let rows = isCopyFirst ? [copy, original] : [original, copy]
        let file = purchases(rows.joined(separator: "\n"), headings: "Character,Item,Price,Purchase ID")
        let waits = LineOutcome.waits(.samePurchaseTwice(name: "Odd Trinket"))
        #expect(trip.preview(file).outcomes == [waits, waits])
        trip.answer(isCopyFirst ? 2 : 3, of: file) { $0.isAnother = true }
        let preview = trip.write(file)
        #expect(preview.outcomes == (isCopyFirst ? [.adds, .isThere] : [.isThere, .adds]))
        #expect(Set(trip.wealth().purchases.values.map(\.name)) == ["Odd Trinket", "Odd Bauble"])
        // The same file once more, without the answer: the copy is known by its line.
        trip.answers = ImportAnswers()
        #expect(trip.preview(file).outcomes == [.isThere, .isThere])
    }

    @Test func aCopyWaitsAlsoWhenTheOtherLineCannotBeRead() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.add(
            Purchase(id: "typed", name: "Odd Trinket", unitPrice: 400))
        let preview = trip.preview(purchases(
            "2001,Odd Trinket,a lot,typed\n2001,Odd Bauble,5,typed", headings: "Character,Item,Price,Purchase ID"))
        #expect(preview.line(3)?.outcome == .waits(.samePurchaseTwice(name: "Odd Trinket")))
    }

    @Test(arguments: [("x", 500, true), ("x", 501, false), ("é", 250, true), ("é", 251, false)])
    func aTextTooLongToBeANameWaits(letter: String, count: Int, isTaken: Bool) {
        let text = String(repeating: letter, count: count)
        #expect(trip.preview(purchases("2001,\(text),1,,")).line(2)?.outcome
            == (isTaken ? .adds : .waits(.unreadable(heading: "Item", text: text))))
        let linked = trip.preview(purchases(
            "2001,Rope,1,boon,1,\(text)", headings: "Character,Item,Price,Access Kind,Access ID,Access Source"))
        #expect(linked.line(2)?.outcome
            == (isTaken ? .adds : .waits(.unreadable(heading: "Access Source", text: text))))
    }

    @Test func equalLinesAddOnlyWhatIsMissing() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.add(
            Purchase(id: "typed", name: "Healing Potion (Minor)", unitPrice: 400))
        let line = "2001,Minor Healing Potion,4,,\n"
        let file = purchases(line + line + line)
        let first = trip.write(file)
        #expect(first.outcomes == [.isThere, .adds, .adds])
        #expect(trip.wealth().purchases.count == 3)
        #expect(trip.preview(file).outcomes == [.isThere, .isThere, .isThere])
        #expect(trip.preview(purchases(line)).outcomes == [.isThere])
        #expect(trip.preview(purchases(line)).changes.isEmpty)
    }

    /// The lines' own IDs: what the player changed since isn't added again or overwritten.
    @Test func aPurchaseChangedSinceItsImportIsLeftAlone() {
        var trip = trip
        let file = purchases("2001,Rope,1,,\n2001,Rope,1,,")
        let ids = trip.write(file).added.map(\.id)
        trip.record.settings[ImportFixture.valeria]?.wealth.purchases[ids[0]]?.unitPrice = 300
        let preview = trip.preview(file)
        #expect(preview.outcomes == [.isThere, .isThere])
        #expect(preview.lines.map(\.notes) == [[.changedSince], []])
        trip.record.settings[ImportFixture.valeria]?.wealth.remove(ids[1])
        #expect(trip.preview(file).added.map(\.id) == [ids[1]])
    }

    @Test func theSameItemAtAnotherPlaceIsAsked() {
        var trip = trip
        trip.write(purchases("2001,Rope,1,,#6-02"))
        let file = purchases("2001,Rope,1,,#6-02\n2001,Rope,1,,#6-05")
        #expect(trip.preview(file).outcomes == [.isThere, .adds])
        let moved = purchases("2001,Rope,1,,#6-05")
        let preview = trip.preview(moved)
        guard case .waits(.atAnotherPlace(let place)) = preview.outcomes.first else {
            Issue.record("It isn't asked about")
            return
        }
        #expect(place.key == "1234#1" && place.title == "#6-02: The Lantern Fair" && place.day == "2026-10-03")
        trip.answer(2, of: moved) { $0.isAnother = true }
        #expect(trip.preview(moved).outcomes == [.adds])
    }

    @Test func aSaleIsFilledInAndNeverChanged() {
        var trip = trip
        let headings = "Character,Item,Price,Sold After"
        trip.write(purchases("2001,Rope,1,\n2001,Net,1,#6-05", headings: headings))
        let later = trip.write(purchases("2001,Rope,1,#6-05\n2001,Net,1,#6-02\n2001,Net,1,", headings: headings))
        #expect(later.outcomes == [.fills(["Sold After"]), .isThere, .adds])
        #expect(later.line(3)?.notes == [.keeps(heading: "Sold After")])
        #expect(trip.wealth().purchases.values.compactMap(\.soldAfter) == ["1234#2", "1234#2"])
    }

    @Test func aPurchaseIDFindsThePurchaseThatHasIt() {
        var trip = trip
        trip.record.settings[ImportFixture.valeria]?.wealth.add(Purchase(id: "p1", name: "Rope", unitPrice: 50))
        let preview = trip.write(purchases(
            "2001,Rope,9,p1,boon,b1,A Boon,Pip\n2001,Hook,1,p2,,,,",
            headings: "Character,Item,Price,Purchase ID,Access Kind,Access ID,Access Source,Access Character"))
        #expect(preview.outcomes == [.fills(["Access ID"]), .adds])
        #expect(preview.line(3)?.notes.contains(.unknownID(heading: "Purchase ID")) == true)
        #expect(trip.wealth().purchases["p1"]?.accessLink?.sourceName == "A Boon")
        #expect(trip.wealth().purchases["p1"]?.unitPrice == 50)
        #expect(trip.wealth().purchases["p2"] == nil)
    }
}
