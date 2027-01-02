import Foundation
import struct OrganizedPlay.PublishedAdventure
import PublishedAdventures
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// The rows Warhorn gives for adventures newer than the shipped table (#202).
struct LearnedLevelTableTests {
    private let shipped = LevelTable(rows: [
        row("PFS2 6-04: An Enkindled Carnival", 3...6), row("PF2 Adventure: The Long Road Home", 5...7)
    ])

    private static func row(_ name: String, _ levels: ClosedRange<Int>, campaign: String = "PFS2") -> AdventureRow {
        AdventureRow(campaign: campaign, name: name, levels: levels)
    }

    @Test func aLearnedRowCountsByItsNumberInItsCampaign() {
        let table = shipped.learning([Self.row("#99-01: A Novelty", 1...4)])
        #expect(table.levels(of: "Pathfinder Society Scenario #99-01: Another Spelling", in: .pathfinder2) == 1...4)
        #expect(table.hasLearned("#99-01: A Novelty", in: .pathfinder2))
        #expect(table.levels(of: "#99-01: A Novelty", in: .starfinder2) == nil)
        #expect(!table.hasLearned("#99-01: A Novelty", in: .starfinder2))
    }

    @Test func theShippedLevelsWin() {
        let table = shipped.learning([Self.row("#6-04: An Enkindled Carnival", 1...4)])
        #expect(table.levels(of: "#6-04: An Enkindled Carnival", in: .pathfinder2) == 3...6)
        #expect(!table.hasLearned("#6-04: An Enkindled Carnival", in: .pathfinder2))
    }

    /// A wrong cover is a wrong picture; wrong levels change a character.
    @Test func aNameAloneTeachesNothing() {
        let novelty = "Adventure: A Novelty"
        let table = shipped.learning([Self.row(novelty, 1...4)])
        #expect(table.levels(of: novelty, in: .pathfinder2) == nil)
        #expect(!table.hasLearned(novelty, in: .pathfinder2))
        #expect([AdventureRow]().corrected(by: [Self.row(novelty, 1...4)]).isEmpty)
    }

    @Test(arguments: [(0, 4), (1, 21), (6, 3)])
    func levelsNoCharacterCanHaveAreNotTaken(lowest: Int, highest: Int) throws {
        let json = ##"[{"campaign":"PFS2","name":"#99-01: A Novelty","lowest":\##(lowest),"highest":\##(highest)}]"##
        let rows = try JSONDecoder().decode([AdventureRow].self, from: Data(json.utf8))
        #expect([AdventureRow]().corrected(by: rows).isEmpty)
        #expect(shipped.learning(rows).levels(of: "#99-01: A Novelty", in: .pathfinder2) == nil)
    }

    @Test func aCorrectionReplacesItsRowAndLeavesTheOthers() {
        let kept = [
            Self.row("#99-01: A Novelty", 1...4), Self.row("#99-02: Another", 5...8),
            Self.row("#99-01: Elsewhere", 1...2, campaign: "SFS2")
        ]
        let corrected = kept.corrected(by: [Self.row("#99-01: A Renamed Novelty", 3...6)])
        #expect(corrected == [Self.row("#99-01: A Renamed Novelty", 3...6), kept[1], kept[2]])
        #expect(kept.corrected(by: []) == kept)
    }
}

private let noveltyTitle = "#99-01: A Novelty"

/// How the account comes to know them.
@MainActor
struct LearnedLevelsStoreTests {
    private let cover = Covers.url("novelty")

    /// A scenario played at 1st level, which paizo.com describes without levels.
    private func snapshot(_ title: String = noveltyTitle, summary: String = "") -> AccountSnapshot {
        let base = SnapshotFactory.snapshot()
        return AccountSnapshot(
            characters: base.characters, sessions: [SessionFactory.session(title: title, summary: summary)],
            fetchedAt: base.fetchedAt)
    }

    private func listed(
        _ levels: ClosedRange<Int>?, title: String = noveltyTitle, cover: URL? = nil
    ) -> [PublishedAdventure] {
        var adventure = Covers.published(title, cover: cover)
        adventure.levelRange = levels
        return [adventure]
    }

    /// A store that saved this account earlier, and reads it again on a refresh.
    private func store(
        _ account: AccountSnapshot, in repository: InMemoryCharacterRepository = InMemoryCharacterRepository()
    ) throws -> CharacterStore {
        try repository.saveSnapshot(account)
        let store = CharacterStore(repository: repository) { account }
        store.load()
        return store
    }

    private func session(in store: CharacterStore) throws -> SessionProgress {
        try #require(store.roster.characters.first?.sessions.first)
    }

    @Test func theCatalogsLevelsHoldTheChronicleAndAreSavedWithTheAccount() async throws {
        let repository = InMemoryCharacterRepository()
        let store = try store(snapshot(), in: repository)
        #expect(try session(in: store).levels == nil)
        #expect(try session(in: store).waitsForLevel == nil)
        await store.useCoverFinder(CoverFinder(search: StubSearch(listed(3...6))))
        let played = try session(in: store)
        #expect(played.levels == LevelRange(lowest: 3, highest: 6))
        #expect(played.hasWarhornsLevels)
        #expect(played.waitsForLevel == 3)
        #expect(played.titleWithLevels == "#99-01: A Novelty (3–6)")
        #expect(AdventureCatalog(roster: store.roster).entries.first?.levelRange == played.levels)
        let saved = [AdventureRow(campaign: "PFS2", name: noveltyTitle, levels: 3...6)]
        #expect(try repository.loadSnapshot()?.learnedLevels == saved)
    }

    @Test func anAccountWhoseCoverWasSavedLongAgoIsAskedForTheLevels() async throws {
        var account = snapshot()
        account.covers = [account.sessions[0].adventureEntry.id: cover]
        let store = try store(account)
        let search = StubSearch(listed(1...4))
        await store.useCoverFinder(CoverFinder(search: search))
        #expect(search.questions == ["99-01"])
        #expect(try session(in: store).levels == LevelRange(lowest: 1, highest: 4))
        #expect(store.cover(of: account.sessions[0]) == cover)
    }

    /// Description or shipped table: with its cover saved, such an adventure is asked for no more.
    @Test(arguments: [
        (noveltyTitle, "A Pathfinder Society Scenario designed for 1st- through 4th-level characters"),
        ("#6-04: An Enkindled Carnival", ""), ("Pathfinder Adventure: An Unheard-Of Novelty", "")
    ])
    func whatIsKnownOrHasNoNumberIsNotAskedFor(title: String, summary: String) async throws {
        var account = snapshot(title, summary: summary)
        account.covers = [account.sessions[0].adventureEntry.id: cover]
        let store = try store(account)
        let search = StubSearch(listed(9...12, title: title))
        await store.useCoverFinder(CoverFinder(search: search))
        #expect(search.questions.isEmpty)
        #expect(store.snapshot?.learnedLevels.isEmpty == true)
    }

    /// More adventures than one pass asks for want their levels each time; the one without a cover still gets its turn.
    @Test func adventuresWithoutACoverComeFirst() async throws {
        let novelties = (1...CharacterStore.coversPerPass + 5).map {
            SessionFactory.session(title: "#98-\($0): Novelty", summary: "", sessionNumber: $0)
        }
        let coverless = SessionFactory.session(sessionNumber: 999)
        let base = SnapshotFactory.snapshot()
        var account = AccountSnapshot(
            characters: base.characters, sessions: novelties + [coverless], fetchedAt: base.fetchedAt)
        account.covers = Dictionary(uniqueKeysWithValues: novelties.map { ($0.adventureEntry.id, cover) })
        let store = try store(account)
        let search = StubSearch(Covers.catalog)
        await store.useCoverFinder(CoverFinder(search: search))
        #expect(search.questions.first == "6-04")
        #expect(search.questions.count == CharacterStore.coversPerPass)
        #expect(store.cover(of: coverless) == Covers.carnival)
    }

    @Test func aRefreshKeepsTheLevelsAndTakesACorrection() async throws {
        let store = try store(snapshot())
        await store.useCoverFinder(CoverFinder(search: StubSearch(listed(3...6))))
        await store.useCoverFinder(CoverFinder(search: StubSearch(failure: URLError(.notConnectedToInternet))))
        await store.refresh()
        await store.waitForCovers()
        #expect(try session(in: store).levels == LevelRange(lowest: 3, highest: 6))
        await store.useCoverFinder(CoverFinder(search: StubSearch(listed(nil))))
        #expect(try session(in: store).levels == LevelRange(lowest: 3, highest: 6))
        await store.useCoverFinder(CoverFinder(search: StubSearch(listed(1...4))))
        #expect(try session(in: store).levels == LevelRange(lowest: 1, highest: 4))
        #expect(store.snapshot?.learnedLevels.count == 1)
    }

    /// An entry with the same name and another number has a cover to show, but no levels to go by.
    @Test func aMatchByNameGivesNoLevels() async throws {
        let store = try store(snapshot("Quest #99: The Unheard-Of Novelty"))
        let search = StubSearch(listed(3...6, title: "Adventure: The Unheard-Of Novelty", cover: cover))
        await store.useCoverFinder(CoverFinder(search: search))
        #expect(search.questions == ["Quest #99"])
        #expect(try store.cover(of: session(in: store).session) == cover)
        #expect(try session(in: store).levels == nil)
    }

    /// A pass asks once for each adventure, also when it lacks both, and an error ends it.
    @Test func aFailedLookupIsNotTriedAgainInItsPass() async throws {
        let store = try store(snapshot())
        let search = StubSearch(failure: URLError(.timedOut))
        await store.useCoverFinder(CoverFinder(search: search))
        #expect(search.questions == ["99-01"])
        #expect(try session(in: store).levels == nil)
    }

    /// An older version saves the account without the levels it doesn't know. Nothing else goes with them, and the
    /// next lookup brings them back.
    @Test func levelsAnOlderVersionDroppedComeBack() async throws {
        var account = snapshot()
        account.covers = [account.sessions[0].adventureEntry.id: cover]
        account.learnedLevels = [AdventureRow(campaign: "PFS2", name: noveltyTitle, levels: 3...6)]
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(account))
        var fields = try #require(encoded as? [String: Any])
        #expect(fields.removeValue(forKey: "learnedLevels") != nil)
        let dropped = try JSONDecoder().decode(
            AccountSnapshot.self, from: JSONSerialization.data(withJSONObject: fields))
        #expect(dropped.sessions == account.sessions && dropped.characters == account.characters)
        #expect(dropped.covers == account.covers && dropped.learnedLevels.isEmpty)
        let store = try store(dropped)
        await store.useCoverFinder(CoverFinder(search: StubSearch(listed(3...6))))
        #expect(store.snapshot?.learnedLevels == account.learnedLevels)
    }
}
