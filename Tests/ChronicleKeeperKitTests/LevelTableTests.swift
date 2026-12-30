import Foundation
import OrganizedPlay
import PublishedAdventures
import Testing
@testable import ChronicleKeeperKit

/// The levels the app ships with, for a session paizo.com gives none for (#202).
struct LevelTableTests {
    private let table = LevelTable(rows: [
        AdventureRow(campaign: "PFS2", name: "PFS2 1-15: A Garden", levels: 1...4),
        AdventureRow(campaign: "SFS2", name: "SFS2 1-15: A Ruin", levels: 3...4),
        AdventureRow(campaign: "PFS2", name: "PF2 Adventure: The Long Road Home", levels: 5...7),
        AdventureRow(campaign: "PFS2", name: "PFS2 7-01: Intro: Year of Tests", levels: 1...2),
        AdventureRow(campaign: "PFS2", name: "PFS2 2-02: One Half", levels: 1...4),
        AdventureRow(campaign: "PFS2", name: "PFS2 2-02: The Other Half", levels: 5...8),
        AdventureRow(campaign: "PFS2", name: "PFS2 2-03: Without Levels"),
        AdventureRow(campaign: "DDAL", name: "DDAL 1-16: Another Game", levels: 1...4)
    ])

    @Test func aNumberMatchesOnlyInsideItsCampaign() {
        #expect(table.levels(of: "#1-15: A Garden", in: .pathfinder2) == 1...4)
        #expect(table.levels(of: "SFS2 #1-15: A Ruin", in: .starfinder2) == 3...4)
        #expect(table.levels(of: "#1-15: A Garden", in: .starfinder1) == nil)
    }

    /// An intro has a number only in the catalog.
    @Test(arguments: [("Adventure: The Long Road Home", 5...7), ("Intro to the Year of Tests", 1...2)])
    func withoutANumberTheWholeNameMatches(title: String, levels: ClosedRange<Int>) {
        #expect(table.levels(of: title, in: .pathfinder2) == levels)
    }

    /// Where a cover would take the name most alike, levels stay unknown.
    @Test(arguments: [
        "The Long Road Home, Part 2", "The Long Road", "#2-02: One Half", "#2-03: Without Levels",
        "#1-16: Another Game", "#9-99: Unheard Of", ""
    ])
    func whatIsNotCertainIsUnknown(title: String) {
        #expect(table.levels(of: title, in: .pathfinder2) == nil)
    }

    // MARK: - The shipped file

    /// paizo.com names these too differently from Warhorn (scripts/adventures-by-hand.json).
    @Test(arguments: [
        ("Pathfinder Beginner Box (Remastered Edition) - Pathfinder Beginner Box: Menace Under Otari - Upper Dungeon",
         SocietyCampaign.pathfinder2),
        ("Starfinder Free RPG Day: Battle for Nova Rush", .starfinder2)
    ])
    func theShippedFileKnowsPaizosOwnNames(title: String, campaign: SocietyCampaign) {
        #expect(LevelTable.bundled.levels(of: title, in: campaign) == 1...1)
    }

    @Test func theShippedFileHasEachAdventureOnceWithLevelsACharacterCanHave() {
        let rows = AdventureRow.bundled
        #expect(rows.count > 1_000)
        #expect(Set(rows.map { "\($0.campaign)|\($0.name)" }).count == rows.count)
        for row in rows {
            #expect(SocietyCampaign(code: row.campaign) != nil, "\(row.name)")
            #expect((row.lowest == nil) == (row.highest == nil), "\(row.name)")
            guard let lowest = row.lowest, let highest = row.highest else { continue }
            #expect(1 <= lowest && lowest <= highest && highest <= 20, "\(row.name)")
        }
    }

    /// None is lost to another of the same number or name: a refresh that brings such a pair fails here first.
    @Test func theShippedFilesAdventuresAreFoundUnderTheirOwnNames() {
        let missing = AdventureRow.bundled.filter { row in
            guard let campaign = SocietyCampaign(code: row.campaign), let lowest = row.lowest, let highest = row.highest
            else { return false }
            return LevelTable.bundled.levels(of: WarhornName.paizoTitle(of: row.name), in: campaign) != lowest...highest
        }
        #expect(missing.map(\.name) == [])
    }

    // MARK: - A session's levels

    private func session(_ title: String, summary: String = "", campaign: Campaign) -> PlayedSession {
        SessionFactory.session(
            title: title, summary: summary,
            points: SessionPoints(achievementPoints: 4, gmCredits: 0, campaign: campaign))
    }

    /// The adventure the ticket is about: paizo.com gives it no description.
    @Test func aSessionWithoutADescriptionGetsTheShippedLevels() {
        let played = session("SFS2 #1-15: Ruins of the World Soul", campaign: .starfinder2)
        #expect(played.reckoned().levels == LevelRange(lowest: 3, highest: 4))
        #expect(!played.reckoned().hasWarhornsLevels)
        #expect(played.reckoned().titleWithLevels == "SFS2 #1-15: Ruins of the World Soul (3–4)")
        #expect(played.adventureEntry.levelRange == LevelRange(lowest: 3, highest: 4))
        let calculator = ProgressCalculator(campaign: .starfinder2)
        #expect(calculator.pregenLevels(for: played) == LevelRange(lowest: 3, highest: 4))
    }

    @Test func paizosDescriptionWins() {
        let summary = "A Starfinder Society Scenario designed for 5th- through 6th-level characters"
        let played = session("SFS2 #1-15: Ruins of the World Soul", summary: summary, campaign: .starfinder2)
        #expect(played.reckoned().levels == LevelRange(lowest: 5, highest: 6))
    }

    @Test func anotherCampaignsSessionHasNoShippedLevels() {
        #expect(session("#1-15: Ruins of the World Soul", campaign: .other("ACG")).reckoned().levels == nil)
    }

    /// Played at 1st level, the scenario for levels 3 and 4 waits, as it would with a description (R2.6).
    @Test func aChronicleBelowTheShippedLevelsIsHeld() throws {
        let played = session("SFS2 #1-15: Ruins of the World Soul", campaign: .starfinder2)
        let history = ProgressCalculator(campaign: .starfinder2).history(of: [played], settings: CharacterSettings())
        let progress = try #require(history.first)
        #expect(progress.wasHeld && progress.waitsForLevel == 3)
    }
}
