import Foundation
import struct OrganizedPlay.PublishedAdventure
import enum OrganizedPlay.SocietyCampaign
import PublishedAdventures
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

struct RosterAndFinderTests {
    private func roster(settings: [String: CharacterSettings] = [:]) throws -> CharacterRoster {
        let summaries = try SummaryPageParser.characters(in: Fixture.text("summary"))
        let sessions = try Fixture.sessionsPage1().sessions + Fixture.sessionsPage2().sessions
        return CharacterRoster(summaries: summaries, sessions: sessions, settings: settings)
    }

    private func character(_ number: String, in roster: CharacterRoster) throws -> CharacterRecord {
        try #require(roster.characters.first { $0.summary.number == number })
    }

    @Test func matchesEverySessionToACharacter() throws {
        let roster = try roster()
        #expect(roster.unmatchedSessions.isEmpty)
        #expect(roster.characters.reduce(0) { $0 + $1.sessions.count } == 77)
    }

    @Test func matchesGameMasterSessionsByNameAndCampaign() throws {
        let record = try character("123456-2002", in: roster())
        #expect(record.sessions.count == 19)
        #expect(record.sessions.contains { $0.session.isGameMaster })
    }

    @Test func calculatesLevels() throws {
        let roster = try roster()
        #expect(try character("123456-2002", in: roster).level.level == 6)
        #expect(try character("123456-2701", in: roster).level.level == 3)
    }

    @Test func aHigherStartingLevelAddsItsXP() throws {
        let started = try roster(settings: ["123456-2002": CharacterSettings(startingLevel: 5)])
        #expect(try character("123456-2002", in: started).level.level == 10)
    }

    @Test func firstEditionCharactersAlwaysStartAtFirstLevel() throws {
        let unchanged = try character("123456-701", in: roster()).level.level
        let started = try roster(settings: ["123456-701": CharacterSettings(startingLevel: 5)])
        #expect(try character("123456-701", in: started).level.level == unchanged)
    }

    @Test func listsSessionsNewestFirst() throws {
        let dates = try character("123456-2002", in: roster()).sessions.compactMap(\.session.date)
        #expect(dates == dates.sorted(by: >))
    }

    @Test func ordersCampaignsForTheSidebar() throws {
        #expect(try roster().campaigns == [.pathfinder2, .starfinder2, .starfinder1])
    }

    @Test func leavesUnknownCharactersUnmatched() throws {
        let sessions = try Fixture.sessionsPage1().sessions
        let roster = CharacterRoster(summaries: [], sessions: sessions)
        #expect(roster.unmatchedSessions.count == 50)
    }

    @Test func catalogHasOneEntryPerAdventure() throws {
        let sessions = try Fixture.sessionsPage1().sessions + Fixture.sessionsPage2().sessions
        let catalog = AdventureCatalog(sessions: sessions)
        #expect(catalog.entries.count == Set(catalog.entries.map(\.id)).count)
        #expect(catalog.search("6-04").count == 1)
        #expect(catalog.search("", campaign: .starfinder2).allSatisfy { $0.campaign == .starfinder2 })
    }

    @Test func finderPutsCharactersWhoPlayedItLast() throws {
        let roster = try roster()
        let catalog = AdventureCatalog(sessions: roster.characters.flatMap { $0.sessions.map(\.session) })
        let adventure = try #require(catalog.search("6-04").first)
        let candidates = AdventureFinder.candidates(for: adventure, in: roster)
        #expect(candidates.count == roster.characters(in: .pathfinder2).count)
        let played = try #require(candidates.last)
        guard case .alreadyPlayed = played.eligibility else {
            Issue.record("expected alreadyPlayed last")
            return
        }
    }

    @Test func finderChecksTheLevelRange() throws {
        let record = try character("123456-2002", in: roster())
        let reference = AdventureReference(
            productID: "new", title: "#9-01: Untouched",
            summary: "A Pathfinder Society Scenario designed for 1st- through 4th-level characters"
        )
        let adventure = AdventureEntry(reference: reference, campaign: .pathfinder2)
        let range = LevelRange(lowest: 1, highest: 4)
        #expect(AdventureFinder.eligibility(of: record, for: adventure) == .outsideLevels(level: 6, range: range))
    }

    /// Repeatable lets a player replay with another character, never with the one who has it (R2.12, #65).
    @Test func aRepeatableAdventureTheCharacterHasCountsAsPlayed() throws {
        let roster = try roster()
        let bountySession = try #require(
            roster.characters.flatMap(\.sessions).first { $0.kind == .bounty }
        )
        var adventure = AdventureEntry(reference: bountySession.session.adventure, campaign: .pathfinder2)
        adventure.isRepeatable = true
        let player = try #require(roster.characters.first { $0.sessions.contains(bountySession) })
        #expect(AdventureFinder.eligibility(of: player, for: adventure) == .alreadyPlayed(bountySession.date))
    }

    // MARK: - Published adventures

    private func published(
        _ title: String, campaign: SocietyCampaign = .pathfinder2, isRepeatable: Bool = false
    ) -> AdventureEntry {
        var adventure = PublishedAdventure(campaign: campaign, title: title)
        adventure.levelRange = 1...4
        adventure.isRepeatable = isRepeatable
        return AdventureEntry(published: adventure)
    }

    @Test func aPublishedAdventureStandsForTheSessionsThatPlayedIt() {
        let sessions = [
            SessionFactory.session(title: "PFS(2ed) #6-04: An Enkindled Carnival - [Some Con]"),
            SessionFactory.session(title: "Intro: Year of Immortal Influence", summary: ""),
            SessionFactory.session(title: "A Homemade Adventure", summary: "")
        ]
        let found = [
            published("#6-04: An Enkindled Carnival"), published("#6-01: Intro: Year of Immortal Influence"),
            published("#8-01: Never Played")
        ]
        let merged = AdventureCatalog.merged(published: found, own: AdventureCatalog(sessions: sessions).entries)
        #expect(merged.map(\.title) == [
            "#6-01: Intro: Year of Immortal Influence", "#6-04: An Enkindled Carnival", "#8-01: Never Played",
            "A Homemade Adventure"
        ])
        #expect(merged.count == Set(merged.map(\.id)).count)
    }

    @Test func listsCampaignsInTheSidebarsOrderAndTitlesByNumber() {
        let merged = AdventureCatalog.merged(
            published: [
                published("#1-01: Starfinder", campaign: .starfinder2), published("#6-10: Ten"),
                published("#6-04: Four"), published("#6-04: Four Again")
            ],
            own: [])
        #expect(merged.map(\.title) == ["#6-04: Four", "#6-10: Ten", "#1-01: Starfinder"])
    }

    /// paizo.com's own forms, side by side on one Sessions tab (#179): the first season's long titles, shown in the
    /// short form (#201), later ones with the campaign's code in front, and Pathfinder's with the edition.
    @Test func listsAdventuresByTheirNumbersHoweverPaizoWritesThem() {
        let starfinder = [
            "SFS2 #2-01: The First Cut", "SFS2 #1-15: Ruins of the World Soul",
            "Starfinder Society Scenario #1-10: Rites of Rekindling", "SFS2 #1-03: Disaster at Dreamlink Labs",
            "Starfinder Society Scenario #1-09: Abduction"
        ].map {
            SessionFactory.session(
                title: $0, summary: "",
                points: SessionPoints(achievementPoints: 4, gmCredits: 0, campaign: .starfinder2))
        }
        let pathfinder = [
            "A Homemade Adventure", "Pathfinder Bounty #10: Ten", "PFS(2ed) #6-04: An Enkindled Carnival",
            "Pathfinder Bounty #9: Nine", "#1-03: Escaping the Grave"
        ].map { SessionFactory.session(title: $0, summary: "") }
        #expect(AdventureCatalog(sessions: starfinder + pathfinder).entries.map(\.shownTitle) == [
            "#1-03: Escaping the Grave", "PFS(2ed) #6-04: An Enkindled Carnival", "A Homemade Adventure",
            "Pathfinder Bounty #9: Nine", "Pathfinder Bounty #10: Ten",
            "SFS2 #1-03: Disaster at Dreamlink Labs", "#1-09: Abduction", "#1-10: Rites of Rekindling",
            "SFS2 #1-15: Ruins of the World Soul", "SFS2 #2-01: The First Cut"
        ])
    }

    /// The list shows the first season's long titles in the short form (#201), so it goes by that form as well (#179).
    @Test func listsAdventuresByTheTitlesItShows() {
        let sessions = [
            "#1-20: Magic Unleashed", "Starfinder Society Scenario #1-10: Rites of Rekindling",
            "#1-15: Ruins of the World Soul", "Starfinder Society Scenario #1-2: Mystery of the Frozen Moon"
        ].map { SessionFactory.session(title: $0, summary: "") }
        #expect(AdventureCatalog(sessions: sessions).entries.map(\.shownTitle) == [
            "#1-2: Mystery of the Frozen Moon", "#1-10: Rites of Rekindling", "#1-15: Ruins of the World Soul",
            "#1-20: Magic Unleashed"
        ])
    }

    @Test func aRostersCatalogHoldsItsSessionsAdventures() throws {
        let roster = try roster()
        let catalog = AdventureCatalog(roster: roster)
        #expect(catalog.search("6-04").count == 1)
        #expect(catalog.search("1-0", campaign: .pathfinder1).isEmpty)
        #expect(catalog.entries.allSatisfy { $0.coverArt == nil })
    }

    @Test func aPublishedAdventureIsPlayedByItsCodeOrItsName() throws {
        let numbered = SessionFactory.session(title: "PFS(2ed) #6-04: An Enkindled Carnival")
        let intro = SessionFactory.session(title: "Intro: Year of Immortal Influence")
        #expect(published("#6-04: An Enkindled Carnival").matches(numbered))
        #expect(!published("#6-05: Another").matches(numbered))
        #expect(published("#6-01: Intro: Year of Immortal Influence").matches(intro))
        #expect(!published("#5-01: Intro: Year of Boundless Wonder").matches(intro))
        #expect(!published("#6-01: Intro: Year of Immortal Influence", campaign: .starfinder2).matches(intro))
    }

    @Test(arguments: [
        ("Intro to the Year of Battle’s Spark—Enough is Enough",
         "#7-01: Intro: Year of Battle's Spark—Enough is Enough"),
        ("Intro #2: United in Purpose", "Intro #2: United in Purpose"),
        ("Starfinder Free RPG Day: Battle for Nova Rush", "Adventure: Battle for Nova Rush"),
        ("Pathfinder Society Scenario #3: Murder on the Silken Caravan", "#0-03: Murder on the Silken Caravan")
    ])
    func oneAdventureGoesByDifferentTitles(played: String, published: String) {
        #expect(AdventureTitle.isSameName(played, published))
    }

    @Test(arguments: [
        ("Intro: Year of Boundless Wonder", "#6-01: Intro: Year of Immortal Influence"),
        ("The Great Abduction of Absalom", "#1-09: Abduction"),
        ("Intro #1: The Second Confirmation", "Intro #2: United in Purpose"),
        ("#6-04", "#6-05")
    ])
    func differentAdventuresStayApart(first: String, second: String) {
        #expect(!AdventureTitle.isSameName(first, second))
    }

    /// Repeatable or not, a published adventure the character has counts as played (R2.12, #65).
    @Test(arguments: [false, true])
    func aPublishedAdventureTheCharacterPlayedCountsAsPlayed(isRepeatable: Bool) throws {
        let roster = try roster()
        let record = try #require(roster.characters.first { record in
            record.sessions.contains { AdventureClassifier.code(of: $0.session.adventure) == "6-04" }
        })
        let adventure = published("#6-04: An Enkindled Carnival", isRepeatable: isRepeatable)
        guard case .alreadyPlayed = AdventureFinder.eligibility(of: record, for: adventure) else {
            Issue.record("a published adventure the character played should count as played")
            return
        }
    }
}
