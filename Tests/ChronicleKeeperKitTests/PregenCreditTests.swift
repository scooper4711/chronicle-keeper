import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A pregen's Chronicle (R2.13): held until the character reaches the pregen's level, unless the character is at
/// 1st level, which applies it at once with gold as if at 1st level.
struct PregenCreditTests {
    private let pathfinder = ProgressCalculator(campaign: .pathfinder2)

    private func scenario(_ number: Int, levels: String) -> PlayedSession {
        SessionFactory.session(
            title: "#6-0\(number): A Scenario",
            summary: "A Pathfinder Society Scenario designed for \(levels) characters",
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(number) * 86_400), sessionNumber: number)
    }

    private func settings(startingLevel: Int = 1, pregens: [PlayedSession: Int]) -> CharacterSettings {
        var settings = CharacterSettings(startingLevel: startingLevel)
        for (session, level) in pregens { settings.wealth.pregenLevels[session.keyWithinCharacter] = level }
        return settings
    }

    private func progress(_ session: PlayedSession, in history: [SessionProgress]) throws -> SessionProgress {
        try #require(history.first { $0.session.id == session.id })
    }

    @Test func aLowerLevelCharacterWaitsForThePregensLevel() throws {
        let pregen = scenario(1, levels: "1st- through 4th-level")
        let history = pathfinder.history(of: [pregen], settings: settings(startingLevel: 3, pregens: [pregen: 4]))
        let held = try progress(pregen, in: history)
        #expect(held.wasHeld && held.pregenLevel == 4 && !held.isOutOfLevelRange)
        // Nothing is credited yet: it waits for level 4, and its XP stays out of the totals until then.
        #expect(held.waitsForLevel == 4 && held.creditLevel == 4)
        #expect(held.totalXP == 0)
        #expect(SessionCaption.note(on: held) == "(not counted yet)")
        #expect(held.goldLevel == 4)
    }

    @Test func itAppliesOnceTheCharacterReachesThePregensLevel() throws {
        let pregen = scenario(1, levels: "1st- through 4th-level")
        let catchUp = scenario(2, levels: "1st- through 4th-level")
        var settings = settings(startingLevel: 3, pregens: [pregen: 4])
        settings.overrides[catchUp.keyWithinCharacter] = SessionOverride(xp: 12)
        let history = pathfinder.history(of: [pregen, catchUp], settings: settings)
        let held = try progress(pregen, in: history)
        #expect(held.wasHeld && held.creditLevel == 4 && held.waitsForLevel == nil)
        #expect(held.applyOrder > (try progress(catchUp, in: history)).applyOrder)
        #expect(held.totalXP == 16)
    }

    @Test func aFirstLevelCharacterAppliesItAtOnceWithFirstLevelGold() throws {
        let pregen = scenario(1, levels: "3rd- through 6th-level")
        let history = pathfinder.history(of: [pregen], settings: settings(pregens: [pregen: 5]))
        let applied = try progress(pregen, in: history)
        #expect(!applied.wasHeld && applied.isOutOfLevelRange)
        #expect(applied.totalXP == 4 && applied.levelWhenPlayed == 1)
        #expect(applied.goldLevel == 1)
    }

    @Test func aPregenBelowTheCharactersLevelAppliesAtOnce() throws {
        let pregen = scenario(1, levels: "1st- through 4th-level")
        let history = pathfinder.history(of: [pregen], settings: settings(startingLevel: 3, pregens: [pregen: 1]))
        let applied = try progress(pregen, in: history)
        #expect(!applied.wasHeld && applied.totalXP == 4)
    }

    @Test func aHeldPregenChronicleStillLosesXPPastTheAdventuresHighestLevel() throws {
        let pregen = scenario(1, levels: "3rd- through 4th-level")
        let catchUp = scenario(2, levels: "3rd- through 4th-level")
        var settings = settings(startingLevel: 3, pregens: [pregen: 4])
        settings.overrides[pregen.keyWithinCharacter] = SessionOverride(xp: 50)
        settings.overrides[catchUp.keyWithinCharacter] = SessionOverride(xp: 12)
        let held = try progress(pregen, in: pathfinder.history(of: [pregen, catchUp], settings: settings))
        #expect(held.wasHeld && held.xpLost > 0 && held.waitsForLevel == nil)
        #expect(SessionCaption.note(on: held).hasSuffix("lost)"))
    }

    /// Outside the adventure's own levels (1st to 4th here), whether no character has it or the catalog's range
    /// changed: no mark, so it neither waits for good nor loses its XP at the cap.
    @Test(arguments: [0, 5, 21, 99])
    func aLevelOutsideTheAdventuresRangeIsNoMark(level: Int) throws {
        let pregen = scenario(1, levels: "1st- through 4th-level")
        let history = pathfinder.history(of: [pregen], settings: settings(startingLevel: 3, pregens: [pregen: level]))
        let applied = try progress(pregen, in: history)
        #expect(applied.pregenLevel == nil && !applied.wasHeld && applied.totalXP == 4)
    }

    @Test func firstEditionGetsNoMark() throws {
        let pregen = scenario(1, levels: "1st- through 4th-level")
        let first = ProgressCalculator(campaign: .pathfinder1)
        #expect(first.pregenLevels(for: pregen) == nil)
        let history = first.history(of: [pregen], settings: settings(pregens: [pregen: 4]))
        #expect(try progress(pregen, in: history).pregenLevel == nil)
        #expect(pathfinder.pregenLevels(for: pregen) == LevelRange(lowest: 1, highest: 4))
    }

    // MARK: - The levels there are pregens of (Stephen, 2026-12-24)

    private func offered(
        _ session: PlayedSession, marked: Int? = nil, campaign: Campaign = .pathfinder2
    ) throws -> [Int] {
        let calculator = ProgressCalculator(campaign: campaign)
        let marks = marked.map { [session: $0] } ?? [:]
        let history = calculator.history(of: [session], settings: settings(pregens: marks))
        return try progress(session, in: history).offeredPregenLevels
    }

    @Test func onlyThePregensThereAreAreOffered() throws {
        #expect(try offered(scenario(1, levels: "1st- through 4th-level")) == [1, 3])
        #expect(try offered(scenario(1, levels: "3rd- through 6th-level")) == [3, 5])
        #expect(try offered(withoutLevels) == [1, 3, 5])
    }

    @Test func nothingIsOfferedWhereNoPregenFits() throws {
        #expect(try offered(scenario(1, levels: "2nd-level")).isEmpty)
        #expect(try offered(scenario(1, levels: "7th- through 10th-level")).isEmpty)
        #expect(try offered(scenario(1, levels: "1st- through 4th-level"), campaign: .pathfinder1).isEmpty)
    }

    /// Builds 541 and 643 offered every level. Such a mark counts as before, so that nobody's XP changes, and stays on
    /// offer, so that the menu shows it.
    @Test func anotherLevelMarkedBeforeStillCountsAndShows() throws {
        let pregen = scenario(1, levels: "1st- through 4th-level")
        #expect(try offered(pregen, marked: 4) == [1, 3, 4])
        #expect(try offered(pregen, marked: 3) == [1, 3])
        #expect(try offered(scenario(1, levels: "7th- through 10th-level"), marked: 7) == [7])
        let history = pathfinder.history(of: [pregen], settings: settings(startingLevel: 3, pregens: [pregen: 4]))
        let held = try progress(pregen, in: history)
        #expect(held.pregenLevel == 4 && held.waitsForLevel == 4)
    }

    // MARK: - An adventure whose levels aren't known (#265)

    /// Neither paizo.com's description nor the table the app ships with knows its levels, as for one newer than the
    /// app.
    private let withoutLevels = SessionFactory.session(title: "#99-15: Not Published Yet", summary: "")

    @Test(arguments: [Campaign.pathfinder2, .starfinder2])
    func aPregenCanBeMarkedWithoutKnownLevels(campaign: Campaign) {
        let levels = ProgressCalculator(campaign: campaign).pregenLevels(for: withoutLevels)
        #expect(levels == LevelRange(lowest: 1, highest: 20))
    }

    @Test func withoutKnownLevelsItWaitsForThePregensLevel() throws {
        let history = pathfinder.history(
            of: [withoutLevels], settings: settings(startingLevel: 3, pregens: [withoutLevels: 5]))
        let held = try progress(withoutLevels, in: history)
        #expect(held.pregenLevel == 5 && held.wasHeld && held.waitsForLevel == 5)
        #expect(held.goldLevel == 5 && held.totalXP == 0)
    }

    @Test func withoutKnownLevelsAFirstLevelCharacterStillAppliesItAtOnce() throws {
        let history = pathfinder.history(of: [withoutLevels], settings: settings(pregens: [withoutLevels: 5]))
        let applied = try progress(withoutLevels, in: history)
        #expect(applied.pregenLevel == 5 && !applied.wasHeld && applied.totalXP == 4 && applied.goldLevel == 1)
    }

    /// GM credit is a pregen of the adventure's lowest level (R2.13), which isn't known here: it applies as it did,
    /// with no mark and nothing to choose.
    @Test func withoutKnownLevelsGMCreditAppliesAtOnceWithoutAChoice() throws {
        let credit = SessionFactory.session(
            title: "#99-15: Not Published Yet", summary: "",
            points: SessionPoints(achievementPoints: 4, gmCredits: 1, campaign: .starfinder2))
        let applied = try progress(credit, in: pathfinder.history(of: [credit], settings: CharacterSettings()))
        #expect(applied.pregenLevel == nil && applied.heldLevel == nil)
        #expect(!applied.wasHeld && applied.totalXP == 4)
    }

    /// Another device or a file can hold anything: a level no character has is still no mark.
    @Test(arguments: [0, 21, 99])
    func withoutKnownLevelsALevelNoCharacterHasIsNoMark(level: Int) throws {
        let history = pathfinder.history(
            of: [withoutLevels], settings: settings(startingLevel: 3, pregens: [withoutLevels: level]))
        #expect(try progress(withoutLevels, in: history).pregenLevel == nil)
    }

    @Test func gmCreditIsOfferedNoMarkAndAStoredOneChangesNothing() throws {
        let credit = DuplicateFactory.session("#6-04: An Enkindled Carnival", day: 1, isGameMaster: true)
        #expect(credit.isGameMaster)
        #expect(pathfinder.pregenLevels(for: credit) == nil)
        let history = pathfinder.history(of: [credit], settings: settings(startingLevel: 3, pregens: [credit: 4]))
        let applied = try progress(credit, in: history)
        #expect(applied.pregenLevel == nil && !applied.wasHeld && applied.totalXP == 4)
    }

    @Test func anUnmarkedSessionIsCreditedAsBefore() throws {
        let session = scenario(1, levels: "1st- through 4th-level")
        let applied = try progress(session, in: pathfinder.history(of: [session], settings: CharacterSettings()))
        #expect(applied.pregenLevel == nil && !applied.wasHeld && applied.totalXP == 4 && applied.goldLevel == 1)
    }

    // MARK: - Storage

    private func json(_ wealth: CharacterWealth) throws -> String {
        try #require(String(bytes: JSONEncoder().encode(wealth), encoding: .utf8))
    }

    @Test(arguments: [
        #"{"earned":{"1234#1":1400},"purchases":{}}"#,
        #"{"earned":{},"pregenLevels":{"1234#2":3},"purchases":{}}"#
    ])
    func aLedgerFileIsWrittenBackAsItWasRead(text: String) throws {
        let read = try JSONDecoder().decode(CharacterWealth.self, from: Data(text.utf8))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(bytes: try encoder.encode(read), encoding: .utf8) == text)
    }

    @Test func pregenLevelsMergePerSession() {
        let ancestor = CharacterWealth()
        var local = ancestor
        local.pregenLevels["a"] = 3
        var remote = ancestor
        remote.pregenLevels["b"] = 5
        #expect(WealthMerge.merge(local: local, remote: remote, ancestor: ancestor).pregenLevels == ["a": 3, "b": 5])
    }

    @Test func aMovedSessionTakesItsPregenAlong() throws {
        var settings = CharacterSettings()
        settings.wealth.pregenLevels["1234#7"] = 3
        #expect(settings.reportedSessionKeys == ["1234#7"])
        let taken = settings.takeSession("1234#7")
        let transfer = try #require(taken)
        let session = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.file(transfer, under: session)
        #expect(settings.wealth.pregenLevels == [session.keyWithinCharacter: 3])
    }
}
