import Foundation
import Testing
@testable import ChronicleKeeperKit
@testable import ChronicleKeeperLedgerUI

/// What the ledger says about an adventure's level (R5.16, #307).
struct LedgerLevelTextTests {
    private let levels1To4 = "A Pathfinder Society Scenario designed for 1st- through 4th-level characters"
    private let levels3To6 = "A Pathfinder Society Scenario designed for 3rd- through 6th-level characters"

    private func session(_ day: Int, summary: String, isGameMaster: Bool = false) -> PlayedSession {
        SessionFactory.session(
            title: "#6-\(10 + day): A Scenario", summary: summary,
            points: SessionPoints(achievementPoints: 4, gmCredits: isGameMaster ? 1 : 0, campaign: .pathfinder2),
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day)
    }

    /// The line of the session of day 1, with one more session after it that gives `laterXP`.
    private func text(
        of first: PlayedSession, xp: Double = 4, laterXP: Double? = nil,
        configure: (inout CharacterSettings) -> Void = { _ in }
    ) throws -> String? {
        let later = session(2, summary: levels1To4)
        var settings = CharacterSettings(startingLevel: 1)
        settings.overrides[first.keyWithinCharacter] = SessionOverride(xp: xp)
        settings.overrides[later.keyWithinCharacter] = laterXP.map { SessionOverride(xp: $0) }
        configure(&settings)
        let record = DuplicateFactory.record(laterXP == nil ? [first] : [first, later], settings: settings)
        return try text(of: first, in: record)
    }

    private func text(of session: PlayedSession, in record: CharacterRecord) throws -> String? {
        let group = try #require(WealthLedger(record: record).groups.first { $0.id == session.keyWithinCharacter })
        guard case .session(let progress) = group.place else { return "" }
        return LedgerLevelText.of(progress, levelAfter: group.characterLevel)
    }

    @Test func anAdventureSaysTheLevelItWasPlayedAt() throws {
        #expect(try text(of: session(1, summary: levels1To4)) == "Played at level 1")
    }

    @Test func aLevelGainedIsNamedAsReached() throws {
        #expect(try text(of: session(1, summary: levels1To4), xp: 12) == "Played at level 1, reached level 2")
    }

    @Test func aHeldChronicleSaysWhereItWasCredited() throws {
        let held = session(1, summary: levels3To6)
        #expect(try text(of: held) == "Played at level 1, waits for level 3")
        #expect(try text(of: held, laterXP: 24) == "Played at level 1, credited at level 3")
        #expect(try text(of: held, xp: 12, laterXP: 24) == "Played at level 1, credited at level 3, reached level 4")
    }

    @Test func aPregensLevelIsNotTheCharacters() throws {
        let played = session(1, summary: levels1To4)
        let key = played.keyWithinCharacter
        #expect(try text(of: played) { $0.wealth.pregenLevels[key] = 3 }
            == "Played as a level 3 pregen, credited at level 1")
        #expect(try text(of: played) {
            $0.wealth.pregenLevels[key] = 3
            $0.wealth.creditTimings[key] = "held"
        } == "Played as a level 3 pregen, waits for level 3")
    }

    @Test func gmCreditIsNotCalledPlayed() throws {
        #expect(try text(of: session(1, summary: levels1To4, isGameMaster: true)) == "Credited at level 1")
        #expect(try text(of: session(1, summary: levels3To6, isGameMaster: true)) == "Waits for level 3")
    }

    @Test func gmCreditThatDoesNotCountSaysNothing() throws {
        let played = DuplicateFactory.session("#6-08: Upon Wheels and Rime", day: 1)
        let credit = DuplicateFactory.session("#6-08: Upon Wheels and Rime", day: 2, isGameMaster: true)
        #expect(try text(of: credit, in: DuplicateFactory.record([played, credit])) == nil)
    }

    @Test func aRepeatThatDoesNotCountSaysOnlyHowItWasPlayed() throws {
        let credit = DuplicateFactory.session("#6-08: Upon Wheels and Rime", day: 1, isGameMaster: true)
        let played = DuplicateFactory.session("#6-08: Upon Wheels and Rime", day: 2)
        #expect(try text(of: played, in: DuplicateFactory.record([credit, played])) == "Played at level 1")
        var settings = CharacterSettings()
        settings.wealth.pregenLevels[played.keyWithinCharacter] = 3
        let asPregen = DuplicateFactory.record([credit, played], settings: settings)
        #expect(try text(of: played, in: asPregen) == "Played as a level 3 pregen")
    }
}
