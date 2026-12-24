import Foundation
import Testing
@testable import ChronicleKeeperKit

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

    /// The Guide lets a 1st-level character's player hold a higher pregen's Chronicle, also from an adventure for
    /// 1st level (Stephen, 2026-12-22: "Offer a choice").
    @Test func aHigherPregenHasTheChoiceWithinTheAdventuresLevels() throws {
        let played = session(1, summary: "A Pathfinder Society Scenario designed for 1st- through 4th-level characters")
        let now = try progress(of: played, timing: nil, pregen: 3)
        #expect(now.hasFirstLevelChoice && now.heldLevel == 3 && !now.isOutOfLevelRange && now.totalXP == 4)
        #expect(try progress(of: played, timing: "held", pregen: 3).waitsForLevel == 3)
        #expect(try progress(of: played, timing: nil, pregen: 1).heldLevel == nil)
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
        let catchUp = session(3, summary: "Designed for levels 1–4")
        var settings = CharacterSettings()
        settings.overrides[catchUp.keyWithinCharacter] = SessionOverride(xp: 24)
        func progress(_ session: PlayedSession, in history: [SessionProgress]) throws -> SessionProgress {
            try #require(history.first { $0.session.id == session.id })
        }
        let before = pathfinder.history(of: [catchUp, played, credit], settings: settings)
        let held = try progress(played, in: before)
        #expect(try progress(credit, in: before).wasHeld && held.wasHeld && held.creditLevel == 3)
        settings.wealth.setCreditTiming(.whenPlayed, of: played.keyWithinCharacter)
        let after = pathfinder.history(of: [catchUp, played, credit], settings: settings)
        let (other, counted) = (try progress(credit, in: after), try progress(played, in: after))
        #expect(other.wasHeld && other.waitsForLevel == nil && !other.countsBelowLevel)
        #expect(counted.countsBelowLevel && counted.creditLevel == 1)
        #expect(before.map(\.totalXP).max() == 32 && after.map(\.totalXP).max() == 32)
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
