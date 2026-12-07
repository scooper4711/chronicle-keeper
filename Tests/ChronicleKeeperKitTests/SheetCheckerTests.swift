import Foundation
import Testing
@testable import ChronicleKeeperKit

/// The warnings a chronicle sheet raises against its session and the ledger (R1.12).
struct SheetCheckerTests {
    private let number = "123456-2001"
    private let session = SessionFactory.session(reputation: 4)

    /// Valeria (2001), who played the session, and Pip (2002), with what Valeria's sheet and ledger hold.
    private func checker(
        _ reading: SheetReading? = nil, earned: Int? = nil, campaign: Campaign = .pathfinder2,
        session: PlayedSession? = nil
    ) -> SheetChecker {
        let session = session ?? self.session
        var settings = CharacterSettings()
        settings.wealth.sheetReadings[session.keyWithinCharacter] = reading
        settings.wealth.earned[session.keyWithinCharacter] = earned
        let roster = CharacterRoster(
            summaries: [
                CharacterSummary(number: number, campaign: campaign, name: "Valeria", factions: [], standing: []),
                CharacterSummary(number: "123456-2002", campaign: campaign, name: "Pip", factions: [], standing: [])
            ],
            sessions: [session], settings: [number: settings])
        return SheetChecker(record: roster.characters[0], roster: roster)
    }

    private func reading(_ change: (inout SheetReading) -> Void) -> SheetReading {
        var reading = SheetReading()
        change(&reading)
        return reading
    }

    private func kinds(_ reading: SheetReading, earned: Int? = nil) -> [SheetMismatch.Kind] {
        checker(reading, earned: earned).warnings(for: session).map(\.kind)
    }

    @Test func aSheetThatAgreesRaisesNothing() {
        let agreeing = reading {
            $0.code = "6-04"
            $0.playerNumber = "123456"
            $0.characterPart = "2001"
            $0.xp = 4
            $0.funds = 2000
        }
        #expect(kinds(agreeing, earned: 2000).isEmpty)
    }

    @Test func aSessionWithoutAReadingRaisesNothing() {
        #expect(checker().warnings(for: session).isEmpty)
    }

    @Test func anUnreadFieldRaisesNothing() {
        #expect(kinds(SheetReading(), earned: 2000).isEmpty)
    }

    // MARK: - Character

    @Test func anotherCharactersPartWarnsAndNamesBoth() throws {
        let warning = try #require(checker(reading { $0.characterPart = "2002" }).warnings(for: session).first)
        #expect(warning.kind == .character)
        #expect(warning.message == "The sheet is for character number 2002, Pip. "
            + "paizo.com reported this session for 2001, Valeria.")
    }

    @Test func aPartNoCharacterHasIsNamedByNumberOnly() throws {
        let warning = try #require(checker(reading { $0.characterPart = "2702" }).warnings(for: session).first)
        #expect(warning.message.hasPrefix("The sheet is for character number 2702. "))
    }

    /// Recognition misread a digit of the real sheet's Organized Play number with full confidence.
    @Test func aDifferentOrganizedPlayNumberAloneDoesNotWarn() {
        #expect(kinds(reading { $0.playerNumber = "123451"; $0.characterPart = "2001" }).isEmpty)
    }

    // MARK: - Adventure

    @Test func anotherAdventuresCodeWarns() throws {
        let warning = try #require(checker(reading { $0.code = "6-05" }).warnings(for: session).first)
        #expect(warning.kind == .adventure)
        #expect(warning.message == "The sheet is for 6-05. This session is #6-04: An Enkindled Carnival.")
    }

    @Test func aSessionWithoutACodeIsNotCompared() {
        let unnumbered = SessionFactory.session(title: "Free RPG Day Adventure", summary: "")
        let checker = checker(reading { $0.code = "6-05" }, session: unnumbered)
        #expect(checker.warnings(for: unnumbered).isEmpty)
    }

    // MARK: - XP

    @Test func xpThatDiffersFromTheRecordWarns() throws {
        let warning = try #require(checker(reading { $0.xp = 2 }).warnings(for: session).first)
        #expect(warning.kind == .xp)
        #expect(warning.message == "The sheet gives 2 XP. paizo.com's record gives 4.")
    }

    @Test func xpTheAdventureCannotGiveSaysItIsNotCounted() throws {
        let warning = try #require(checker(reading { $0.xp = 9 }).warnings(for: session).first)
        #expect(warning.kind == .xp)
        #expect(warning.message.hasSuffix("which this adventure can't give, so it isn't counted."))
    }

    /// Reputation that is neither the full amount nor its half says nothing of the track, so the record's XP is
    /// a guess from the character's default track.
    @Test func aRecordThatOnlyGuessesIsNotCompared() {
        let unclear = SessionFactory.session(reputation: 3)
        let checker = checker(reading { $0.xp = 2 }, session: unclear)
        #expect(checker.warnings(for: unclear).isEmpty)
    }

    @Test func anEstimatedXPIsNotCompared() {
        let unruled = SessionFactory.session(title: "Free RPG Day Adventure", summary: "", reputation: nil)
        let checker = checker(reading { $0.xp = 12 }, session: unruled)
        #expect(checker.warnings(for: unruled).isEmpty)
    }

    // MARK: - Gold

    @Test func goldThatDiffersFromTheLedgerWarnsInTheCampaignsMoney() throws {
        let warning = try #require(checker(reading { $0.funds = 2200 }, earned: 2000).warnings(for: session).first)
        #expect(warning.kind == .funds)
        #expect(warning.message.contains("gp"))
        let credits = checker(reading { $0.funds = 2200 }, earned: 2000, campaign: .starfinder2)
        #expect(credits.warnings(for: session).first?.message.contains("credits") == true)
    }

    @Test func anEmptyLedgerFieldNeverDisagrees() {
        #expect(kinds(reading { $0.funds = 2200 }).isEmpty)
    }

    // MARK: - Clearing

    @Test func aClearedWarningStaysAwayUntilTheSheetSaysSomethingElse() throws {
        var misread = reading { $0.characterPart = "2002"; $0.xp = 2 }
        let ids = checker(misread).warnings(for: session).map(\.id)
        #expect(ids == ["character:2002", "xp:2.0"])
        misread.clearedWarnings = Set(ids)
        #expect(kinds(misread).isEmpty)
        misread.characterPart = "2702"
        #expect(kinds(misread) == [.character])
    }

    @Test func theConfirmationSeesClearedMismatchesToo() {
        var misread = reading { $0.characterPart = "2002" }
        misread.clearedWarnings = ["character:2002"]
        #expect(checker(misread).mismatches(of: misread, with: session).map(\.kind) == [.character])
    }

    // MARK: - A sheet added ahead of its report (R1.14)

    /// Valeria with a sheet paizo.com has no session for, beside the fixture's session of #6-04.
    private func unreported(_ reading: SheetReading) -> (SheetChecker, PlayedSession) {
        let roster = UnreportedFactory.roster(sheets: ["a": reading])
        let record = roster.characters[0]
        return (SheetChecker(record: record, roster: roster), record.sessions[0].session)
    }

    @Test func anUnreportedSheetIsComparedWithNoRecord() {
        // 2 XP on a session of the default track would disagree with a record's 4.
        let (checker, sheet) = unreported(UnreportedFactory.reading { $0.xp = 2; $0.characterPart = "2001" })
        #expect(checker.warnings(for: sheet).isEmpty)
    }

    @Test func anUnreportedSheetStillCantGiveImpossibleXP() {
        let (checker, sheet) = unreported(UnreportedFactory.reading { $0.xp = 7 })
        #expect(checker.warnings(for: sheet).map(\.kind) == [.xp])
    }

    @Test func anUnreportedSheetForAnotherCharacterSaysWhoItWasAddedTo() throws {
        let (checker, sheet) = unreported(UnreportedFactory.reading { $0.characterPart = "2002" })
        let warning = try #require(checker.warnings(for: sheet).first)
        #expect(warning.kind == .character)
        #expect(warning.message == "The sheet is for character number 2002, Pip Underbough. "
            + "You added it to 2001, Valeria Stonebrook.")
    }

    @Test func anUnreportedSheetOfAnAdventurePaizoAlreadyListsSaysSo() throws {
        let (checker, sheet) = unreported(UnreportedFactory.reading(code: "6-04"))
        let warning = try #require(checker.warnings(for: sheet).first)
        #expect(warning.kind == .adventure)
        #expect(warning.id == "adventure:listed:6-04")
        #expect(warning.message.hasPrefix("paizo.com already lists #6-04: An Enkindled Carnival for this character "
            + "(played "))
        #expect(warning.message.hasSuffix("unless a Replay covers this session, so check the scenario number."))
    }

    // MARK: - A chronicle the character already has (#65)

    /// Valeria with these sheets and sessions, and the session of the sheet with ID `id`.
    private func duplicate(
        _ id: String, sheets: [String: SheetReading], sessions: [PlayedSession] = []
    ) throws -> [SheetMismatch] {
        let roster = UnreportedFactory.roster(sheets: sheets, sessions: sessions)
        let record = roster.characters[0]
        let sheet = try #require(record.sessions.first { $0.session.unreportedID == id })
        return SheetChecker(record: record, roster: roster).warnings(for: sheet.session)
    }

    @Test func aSheetOfANewAdventureRaisesNothing() throws {
        #expect(try duplicate("a", sheets: ["a": UnreportedFactory.reading(code: "6-05")]).isEmpty)
    }

    @Test func aSheetOfAnAdventureTheCharacterHadGMCreditForSaysSo() throws {
        let credit = SessionFactory.session(
            title: "PFS(2ed) #6-05: Another Tale - [Some Con]",
            points: SessionPoints(achievementPoints: 4, gmCredits: 1, campaign: .pathfinder2))
        let warnings = try duplicate("a", sheets: ["a": UnreportedFactory.reading(code: "6-05")], sessions: [credit])
        let warning = try #require(warnings.first)
        #expect(warning.id == "adventure:listed:6-05")
        #expect(warning.message.contains("for this character (GM credit, "))
    }

    @Test func aSecondUnreportedSheetOfOneAdventureNamesTheFirst() throws {
        let first = UnreportedFactory.reading(code: "6-05") { $0.playedOn = "2026-05-01" }
        let second = UnreportedFactory.reading(code: "6-05") { $0.playedOn = "2026-06-01" }
        let sheets = ["first": first, "second": second]
        let warning = try #require(try duplicate("second", sheets: sheets).first)
        #expect(warning.id == "adventure:added:6-05")
        #expect(warning.message.hasPrefix("This character already has a chronicle sheet of #6-05 (played "))
        #expect(try duplicate("first", sheets: sheets).isEmpty)
    }

    @Test func aSheetNotKeptYetIsComparedWithEveryOtherSheet() throws {
        let roster = UnreportedFactory.roster(sheets: ["kept": UnreportedFactory.reading(code: "6-05")])
        let record = roster.characters[0]
        let fresh = UnreportedSheet.session(id: "new", reading: SheetReading(), for: record.summary)
        let mismatches = SheetChecker(record: record, roster: roster)
            .mismatches(of: UnreportedFactory.reading(code: "6-05"), with: fresh)
        #expect(mismatches.map(\.id) == ["adventure:added:6-05"])
    }
}
