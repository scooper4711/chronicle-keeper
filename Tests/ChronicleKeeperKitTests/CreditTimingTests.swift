import Foundation
import Testing
@testable import ChronicleKeeperKit

/// When a credit given to a 1st-level character below its adventure's range applies (R2.13): a pregen's Chronicle
/// at once unless the player holds it, GM credit held unless the player applies it at once.
struct CreditTimingTests {
    private let pathfinder = ProgressCalculator(campaign: .pathfinder2)

    private func adventure(_ day: Int, levels: String, isGameMaster: Bool = false) -> PlayedSession {
        SessionFactory.session(
            title: "#6-\(10 + day): A Scenario",
            summary: "A Pathfinder Society Scenario designed for \(levels) characters",
            points: SessionPoints(achievementPoints: 4, gmCredits: isGameMaster ? 1 : 0, campaign: .pathfinder2),
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day)
    }

    private func gmCredit(_ day: Int = 1) -> PlayedSession {
        adventure(day, levels: "3rd- through 6th-level", isGameMaster: true)
    }

    private func progress(_ session: PlayedSession, in history: [SessionProgress]) throws -> SessionProgress {
        try #require(history.first { $0.session.id == session.id })
    }

    @Test func gmCreditForAFirstLevelCharacterIsHeldByDefault() throws {
        let credit = gmCredit()
        let held = try progress(credit, in: pathfinder.history(of: [credit], settings: CharacterSettings()))
        #expect(held.creditTiming == .held)
        #expect(held.wasHeld && held.waitsForLevel == 3 && held.totalXP == 0)
        #expect(held.goldLevel == 3)
    }

    @Test func gmCreditAppliedAtOnceCountsNowWithFirstLevelGold() throws {
        let credit = gmCredit()
        var settings = CharacterSettings()
        settings.wealth.setCreditTiming(.atOnce, of: credit.keyWithinCharacter)
        let applied = try progress(credit, in: pathfinder.history(of: [credit], settings: settings))
        #expect(applied.creditTiming == .atOnce)
        #expect(!applied.wasHeld && applied.waitsForLevel == nil)
        #expect(applied.levelWhenPlayed == 1 && applied.goldLevel == 1 && applied.totalXP == 4)
    }

    @Test func aPregenGivenToAFirstLevelCharacterCanBeHeld() throws {
        let pregen = adventure(1, levels: "3rd- through 6th-level")
        var settings = CharacterSettings()
        settings.wealth.pregenLevels[pregen.keyWithinCharacter] = 5
        let atOnce = try progress(pregen, in: pathfinder.history(of: [pregen], settings: settings))
        #expect(atOnce.creditTiming == .atOnce && !atOnce.wasHeld)
        settings.wealth.setCreditTiming(.held, of: pregen.keyWithinCharacter)
        let held = try progress(pregen, in: pathfinder.history(of: [pregen], settings: settings))
        #expect(held.creditTiming == .held && held.waitsForLevel == 5)
    }

    /// Applied at once, the GM credit's XP takes the character to level 2 sooner, which releases a Chronicle held
    /// for level 2 that would otherwise still wait.
    @Test func applyingOneAtOnceReleasesAnotherHeldCreditSooner() throws {
        let credit = gmCredit(1)
        let waiting = adventure(2, levels: "2nd- through 5th-level")
        let played = adventure(3, levels: "1st- through 4th-level")
        var settings = CharacterSettings()
        settings.overrides[played.keyWithinCharacter] = SessionOverride(xp: 8)
        let sessions = [credit, waiting, played]
        #expect(try progress(waiting, in: pathfinder.history(of: sessions, settings: settings)).waitsForLevel == 2)
        settings.wealth.setCreditTiming(.atOnce, of: credit.keyWithinCharacter)
        let history = pathfinder.history(of: sessions, settings: settings)
        let released = try progress(waiting, in: history)
        let afterPlayed = try progress(played, in: history).applyOrder
        #expect(released.waitsForLevel == nil && released.applyOrder > afterPlayed)
        #expect(released.totalXP == 16)
    }

    @Test func aChoiceThatDoesntQualifyCountsAsNoneAndStaysInTheFile() throws {
        let played = adventure(1, levels: "3rd- through 6th-level")
        var settings = CharacterSettings()
        settings.wealth.setCreditTiming(.atOnce, of: played.keyWithinCharacter)
        let held = try progress(played, in: pathfinder.history(of: [played], settings: settings))
        #expect(held.wasHeld && held.waitsForLevel == 3)
        let firstEdition = ProgressCalculator(campaign: .pathfinder1)
        #expect(!firstEdition.isPregenCredit(gmCredit()))
        #expect(settings.wealth.creditTimings[played.keyWithinCharacter] == "atOnce")
    }

    @Test func aValueALaterVersionAddsReadsAsNoChoiceAndIsKept() throws {
        let json = Data(#"{"earned":{},"purchases":{},"creditTimings":{"a":"later","b":"atOnce"}}"#.utf8)
        let wealth = try JSONDecoder().decode(CharacterWealth.self, from: json)
        #expect(wealth.creditTiming(of: "a") == nil && wealth.creditTiming(of: "b") == .atOnce)
        let written = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(written.creditTimings == ["a": "later", "b": "atOnce"])
    }

    @Test func aChoiceEqualToTheDefaultIsKept() throws {
        var wealth = CharacterWealth()
        wealth.setCreditTiming(.held, of: "gm")
        let written = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(written.creditTimings == ["gm": "held"])
    }

    @Test func choicesMergePerSessionAndABackToHoldSurvives() {
        var ancestor = CharacterWealth()
        ancestor.setCreditTiming(.atOnce, of: "a")
        var local = ancestor
        local.setCreditTiming(.held, of: "a")
        var remote = ancestor
        remote.setCreditTiming(.atOnce, of: "b")
        let merged = WealthMerge.merge(local: local, remote: remote, ancestor: ancestor)
        #expect(merged.creditTimings == ["a": "held", "b": "atOnce"])
    }

    @Test func aMovedSessionTakesItsChoiceAlong() throws {
        var settings = CharacterSettings()
        settings.wealth.setCreditTiming(.atOnce, of: "1234#7")
        #expect(settings.reportedSessionKeys == ["1234#7"])
        let taken = settings.takeSession("1234#7")
        let transfer = try #require(taken)
        let session = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.file(transfer, under: session)
        #expect(settings.wealth.creditTimings == [session.keyWithinCharacter: "atOnce"])
    }

    /// A device on 1.4.0 rewrites the ledger without knowing the field: it keeps it as an unknown field, so the
    /// choice comes back whole and a merge doesn't read it as removed.
    @Test func aDeviceOnTheReleasedVersionKeepsTheChoice() throws {
        var ancestor = CharacterWealth()
        ancestor.setCreditTiming(.atOnce, of: "gm")
        var olderDevice = try ReleasedLedger.rewrite(ancestor)
        olderDevice.earned["day"] = 300
        let merged = WealthMerge.merge(local: ancestor, remote: olderDevice, ancestor: ancestor)
        #expect(merged.creditTiming(of: "gm") == .atOnce && merged.earned["day"] == 300)
    }
}

/// The player lets a held session count when it was played (R2.13), and the app says so for as long as it is so.
struct CountedBelowLevelTests {
    /// How a session applies: the four outcomes of R2.13's table.
    private enum Outcome { case applies, appliesAtOnce, waits, countsBelow }

    private enum Situation: CaseIterable { case pregenAtFirstLevel, gmCreditAtFirstLevel, aboveFirstLevel, inRange }

    private let pathfinder = ProgressCalculator(campaign: .pathfinder2)
    private let levels5To8 = "A Pathfinder Society Scenario designed for 5th- through 8th-level characters"
    private let levels3To6 = "A Pathfinder Society Scenario designed for 3rd- through 6th-level characters"

    private func session(_ day: Int, summary: String? = nil, gmCredits: Double = 0) -> PlayedSession {
        SessionFactory.session(
            title: "#6-\(10 + day): A Scenario", summary: summary ?? levels5To8,
            points: SessionPoints(achievementPoints: 4, gmCredits: gmCredits, campaign: .pathfinder2),
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day)
    }

    private func progress(
        of session: PlayedSession, in sessions: [PlayedSession] = [], startingLevel: Int = 1, timing: String?,
        pregen: Int? = nil, calculator: ProgressCalculator? = nil
    ) throws -> SessionProgress {
        var settings = CharacterSettings(startingLevel: startingLevel)
        settings.wealth.creditTimings[session.keyWithinCharacter] = timing
        settings.wealth.pregenLevels[session.keyWithinCharacter] = pregen
        let history = (calculator ?? pathfinder).history(of: sessions + [session], settings: settings)
        return try #require(history.first { $0.session.id == session.id })
    }

    private func outcome(_ progress: SessionProgress) -> Outcome {
        if progress.waitsForLevel != nil { return .waits }
        if progress.countsBelowLevel { return .countsBelow }
        return progress.hasFirstLevelChoice ? .appliesAtOnce : .applies
    }

    /// R2.13's table, cell by cell.
    @Test(arguments: [nil, "atOnce", "held", "whenPlayed", "a later version's"])
    func everyStoredValueInEverySituation(timing: String?) throws {
        for situation in Situation.allCases {
            let expected: Outcome = switch (situation, timing) {
            case (.inRange, _): .applies
            case (.aboveFirstLevel, "whenPlayed"): .countsBelow
            case (.aboveFirstLevel, _), (_, "held"): .waits
            case (_, "atOnce"), (_, "whenPlayed"), (.pregenAtFirstLevel, _): .appliesAtOnce
            case (.gmCreditAtFirstLevel, _): .waits
            }
            let progress = switch situation {
            case .pregenAtFirstLevel: try progress(of: session(1), timing: timing, pregen: 5)
            case .gmCreditAtFirstLevel: try progress(of: session(1, gmCredits: 1), timing: timing)
            case .aboveFirstLevel: try progress(of: session(1), startingLevel: 3, timing: timing, pregen: 5)
            case .inRange: try progress(of: session(1), startingLevel: 5, timing: timing)
            }
            #expect(outcome(progress) == expected, "\(situation), \(timing ?? "none")")
        }
    }

    @Test func itCountsInFullAtTheLevelWhenPlayed() throws {
        let counted = try progress(of: session(1), startingLevel: 3, timing: "whenPlayed")
        #expect(counted.totalXP == 4 && counted.xpLost == 0 && counted.creditLevel == 3)
        #expect(counted.heldLevel == 5 && counted.isOutOfLevelRange && counted.goldLevel == 3)
    }

    /// At 1st level only a pregen's Chronicle and GM credit may apply early by the Guide: the character's own session
    /// is flagged there too, in a first edition as in a second.
    @Test(arguments: [Campaign.pathfinder1, .pathfinder2, .starfinder1, .starfinder2])
    func theCharactersOwnSessionIsFlaggedAtFirstLevel(campaign: Campaign) throws {
        let calculator = ProgressCalculator(campaign: campaign)
        #expect(outcome(try progress(of: session(1), timing: "whenPlayed", calculator: calculator)) == .countsBelow)
        #expect(outcome(try progress(of: session(1), timing: "atOnce", calculator: calculator)) == .waits)
    }

    /// The Guide's one early case awards gold for the earning character's level, not the pregen's.
    @Test func aPregensGoldIsForTheCharactersLevelWhenItCountsBelowThePregens() throws {
        let played = session(1, summary: levels3To6)
        let counted = try progress(of: played, startingLevel: 3, timing: "whenPlayed", pregen: 5)
        #expect(counted.countsBelowLevel && !counted.isOutOfLevelRange)
        #expect(counted.heldLevel == 5 && counted.goldLevel == 3)
    }

    /// The flag follows the reckoning, not what is stored: gone while the level is in range, back when an earlier
    /// session is taken away.
    @Test func theFlagComesAndGoesWithTheReckoning() throws {
        let earlier = session(1, summary: levels3To6)
        let later = session(2)
        var settings = CharacterSettings(startingLevel: 3)
        settings.overrides[earlier.keyWithinCharacter] = SessionOverride(xp: 24)
        settings.wealth.setCreditTiming(.whenPlayed, of: later.keyWithinCharacter)
        func counted(_ sessions: [PlayedSession]) throws -> SessionProgress {
            try #require(pathfinder.history(of: sessions, settings: settings).first { $0.session.id == later.id })
        }
        let inRange = try counted([earlier, later])
        #expect(outcome(inRange) == .applies && inRange.heldLevel == nil && SessionCaption.note(on: inRange).isEmpty)
        let below = try counted([later])
        #expect(outcome(below) == .countsBelow && SessionCaption.note(on: below) == "(counted at level 3)")
    }

    /// A held session beside held GM credit, both applied since: letting the played one count from when it was played
    /// flags that one alone, and the character ends with the same XP.
    @Test func lettingOneCountLeavesTheOtherHeldAndTheTotalAlone() throws {
        let credit = session(1, summary: levels3To6, gmCredits: 1)
        let played = session(2, summary: levels3To6)
        let catchUp = session(3, summary: "A Pathfinder Society Scenario designed for 1st- through 4th-level characters")
        var settings = CharacterSettings()
        settings.overrides[catchUp.keyWithinCharacter] = SessionOverride(xp: 24)
        func history() throws -> (credit: SessionProgress, played: SessionProgress, total: Double?) {
            let history = pathfinder.history(of: [catchUp, played, credit], settings: settings)
            return (try #require(history.first { $0.session.id == credit.id }),
                    try #require(history.first { $0.session.id == played.id }), history.map(\.totalXP).max())
        }
        let before = try history()
        #expect(before.credit.wasHeld && before.played.wasHeld && before.played.creditLevel == 3)
        settings.wealth.setCreditTiming(.whenPlayed, of: played.keyWithinCharacter)
        let after = try history()
        #expect(after.credit.wasHeld && after.credit.waitsForLevel == nil && !after.credit.countsBelowLevel)
        #expect(after.played.countsBelowLevel && after.played.creditLevel == 1)
        #expect(before.total == 32 && after.total == before.total)
    }

    /// Only a session the player let count says so: not an ordinary one, nor a pregen's applied at once.
    @Test func theListFlagsOnlyWhatThePlayerLetCount() throws {
        let counted = try progress(of: session(1), startingLevel: 3, timing: "whenPlayed")
        #expect(SessionCaption.text(for: counted, showsReputation: false) == "Scenario · 4 XP (counted at level 3)")
        let ordinary = try progress(of: session(1), startingLevel: 5, timing: nil)
        #expect(SessionCaption.text(for: ordinary, showsReputation: false) == "Scenario · 4 XP")
        let atOnce = try progress(of: session(1), timing: nil, pregen: 5)
        #expect(SessionCaption.text(for: atOnce, showsReputation: false) == "Scenario · 4 XP")
    }

    /// A repeat no Replay covers counts nowhere, so there is nothing to flag or to choose.
    @Test func aRepeatThatDoesntCountIsNotFlagged() throws {
        let first = session(1, summary: levels3To6)
        let repeated = SessionFactory.session(
            title: first.adventure.title, summary: levels5To8, date: Date(timeIntervalSince1970: 1_781_000_000),
            sessionNumber: 9)
        let progress = try progress(of: repeated, in: [first], startingLevel: 3, timing: "whenPlayed")
        #expect(!progress.counts && !progress.countsBelowLevel && !progress.isOutOfLevelRange)
        #expect(SessionCaption.note(on: progress) == "(not counted)")
    }
}

/// The ledger as 1.4.0 read and wrote it: five fields it knows, the rest kept as unknown fields.
private struct ReleasedLedger: Codable {
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case startingFunds, earned, purchases, sheetReadings, replays
    }

    var known: [String: JSONValue] = [:]
    var unknownFields = UnknownFields()

    /// Reads a ledger the way 1.4.0 did and writes it back, then reads it with today's code.
    static func rewrite(_ wealth: CharacterWealth) throws -> CharacterWealth {
        let released = try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(wealth))
        return try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(released))
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        for key in CodingKeys.allCases {
            known[key.stringValue] = try values.decodeIfPresent(JSONValue.self, forKey: key)
        }
        unknownFields = try UnknownFields(from: decoder, known: Set(CodingKeys.allCases.map(\.stringValue)))
    }

    func encode(to encoder: Encoder) throws {
        try unknownFields.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        for key in CodingKeys.allCases { try values.encodeIfPresent(known[key.stringValue], forKey: key) }
    }
}
