import Foundation
import LevelNotice
import PublishedAdventures
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperDemo
@testable import ChronicleKeeperKit

/// What the notice about new levels lists (#202), from a table of made-up adventures.
struct LevelNoticeTests {
    private let table = LevelTable(rows: (1...4).map {
        AdventureRow(campaign: "PFS2", name: "PFS2 9-0\($0): For Third Level", levels: 3...3)
    } + [AdventureRow(campaign: "PFS2", name: "PFS2 9-07: For Seventh Level", levels: 7...10)])
    private let who = CharacterSummary(
        number: "123456-2001", campaign: .pathfinder2, name: "Valeria Stonebrook", factions: [], standing: [])

    /// An adventure whose levels only the table knows.
    private func unknown(_ number: Int, day: Int) -> PlayedSession { session("#9-0\(number)", day: day, summary: "") }

    private func known(_ number: Int, day: Int) -> PlayedSession {
        session("#8-0\(number)", day: day, summary: "designed for 1st- through 4th-level characters")
    }

    private func session(_ code: String, day: Int, summary: String) -> PlayedSession {
        SessionFactory.session(
            title: "\(code): A Scenario", summary: summary,
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), eventCode: code)
    }

    private func notice(
        _ sessions: [PlayedSession], _ change: (inout CharacterSettings) -> Void = { _ in }
    ) -> LevelNotice {
        var settings = CharacterSettings()
        change(&settings)
        let rosters = [LevelTable.empty, table].map {
            CharacterRoster(summaries: [who], sessions: sessions, settings: [who.number: settings], table: $0)
        }
        return LevelNotice(before: rosters[0], now: rosters[1])
    }

    @Test func aSessionThatWaitsNowIsListedWithWhatItDoes() throws {
        let notice = notice([unknown(1, day: 1), known(1, day: 2)])
        let character = try #require(notice.characters.first)
        #expect(character.name == "Valeria Stonebrook" && character.total == "now 4 XP less")
        #expect(character.sessions.map(\.effect) == [.waits(level: 3)])
        #expect(character.sessions.map(\.explanation) == ["Held until level 3"])
        #expect(character.sessions.map(\.title) == ["#9-01: A Scenario (3)"])
        #expect(notice.title == "Some XP Is Now Waiting" && notice.introduction.contains("XP waits until"))
        #expect(notice.advice.count == 2)
    }

    @Test func aLostLevelIsNamed() {
        let notice = notice([unknown(1, day: 1), known(1, day: 2), known(2, day: 3)])
        #expect(notice.characters.map(\.total) == ["now level 1 instead of 2"])
    }

    @Test func aSessionThePlayerLetsCountIsNotListed() {
        let played = unknown(1, day: 1)
        #expect(notice([played]) { $0.wealth.creditTimings[played.keyWithinCharacter] = "whenPlayed" }.isEmpty)
    }

    /// Held, and applied since: the character has the same XP, so there is nothing to tell.
    @Test func aSessionThatHasAppliedSinceIsNotListed() {
        let enough = (1...6).map { known($0, day: $0 + 1) }
        #expect(notice([unknown(1, day: 1)] + enough).isEmpty)
    }

    /// Four held Chronicles for 3rd level apply at 3rd level; the last would take the character past it, so its XP is
    /// lost without waiting (Maud).
    @Test func xpLostToTheHighestLevelIsListedToo() throws {
        let enough = (1...6).map { known($0, day: $0 + 4) }
        let notice = notice((1...4).map { unknown($0, day: $0) } + enough)
        let character = try #require(notice.characters.first)
        #expect(character.total == "now level 3 instead of 4")
        #expect(character.sessions.map(\.title) == ["#9-04: A Scenario (3)"])
        #expect(character.sessions.first?.explanation
            == "4 XP no longer counts: this adventure can't take a character above its levels.")
        #expect(notice.title == "Some XP Counts Differently" && !notice.introduction.contains("waits"))
        #expect(notice.advice.count == 1)
    }

    /// The first in line waits for level 5 and holds the other back, so the character is past level 3 when that one
    /// comes: all of its XP is lost.
    @Test func xpLostAboveTheLevelsAlreadyIsListedToo() {
        let first = session("#7-01", day: 1, summary: "designed for 5th- through 8th-level characters")
        let enough = (1...9).map { known($0, day: $0 + 4) }
        let notice = notice([first, unknown(1, day: 2)] + enough) {
            $0.overrides[enough[0].keyWithinCharacter] = SessionOverride(xp: 24)
        }
        #expect(notice.characters.flatMap(\.sessions).map(\.effect) == [.loses(xp: 4)])
    }

    /// A pregen's level the adventure turns out not to have: the mark waited for level 5, and now does nothing.
    @Test func aPregenMarkOutsideTheLevelsIsNamed() {
        let played = unknown(1, day: 1)
        let notice = notice([played]) {
            $0.wealth.pregenLevels[played.keyWithinCharacter] = 5
            $0.wealth.creditTimings[played.keyWithinCharacter] = "held"
        }
        #expect(notice.characters.flatMap(\.sessions).map(\.explanation) == [
            "Marked as a level 5 pregen, but this adventure is for level 3, so the mark no longer counts. "
                + "You can choose another under Played As."
        ])
    }

    /// No pregen fits levels 7 to 10, so the session's page has no Played As and the notice doesn't send anyone there.
    @Test func whereNoPregenFitsPlayedAsIsNotNamed() {
        let played = unknown(7, day: 1)
        #expect(notice([played]).advice.map { $0.contains("Played As") } == [false])
        let marked = notice([played]) { $0.wealth.pregenLevels[played.keyWithinCharacter] = 5 }
        #expect(marked.characters.flatMap(\.sessions).map(\.explanation) == [
            "Marked as a level 5 pregen, but this adventure is for levels 7–10, so the mark no longer counts. "
                + "Held until level 7."
        ])
    }

    /// At 1st level a pregen's Chronicle applied at once; without the mark, the session's own levels hold it.
    @Test func aDroppedMarkThatLeavesTheXPWaitingSaysSo() {
        let played = unknown(1, day: 1)
        let notice = notice([played]) { $0.wealth.pregenLevels[played.keyWithinCharacter] = 5 }
        #expect(notice.hasWaitingXP && notice.characters.map(\.total) == ["now 4 XP less"])
        #expect(notice.characters.first?.sessions.first?.explanation.hasSuffix(" Held until level 3.") == true)
    }

    /// The mark held its XP before, and without it the session counts: more XP, and it says which way.
    @Test func moreXPIsToldAsMore() {
        let played = unknown(1, day: 5)
        let notice = notice([played]) {
            $0.startingLevel = 3
            $0.wealth.pregenLevels[played.keyWithinCharacter] = 5
        }
        #expect(notice.characters.map(\.total) == ["now 4 XP more"])
    }

    @Test func nothingChangesWhereTheLevelsWereKnown() {
        #expect(notice([known(1, day: 1), known(2, day: 2)]).isEmpty)
    }
}

/// When the notice comes: once on each device.
@MainActor
struct LevelNoticeKeeperTests {
    private final class Memory { var isSet = false }

    private let memory = Memory()

    private func keeper(isNewInstall: Bool = false) -> LevelNoticeKeeper {
        let mark = LevelNoticeKeeper.Mark { [memory] in memory.isSet } set: { [memory] in memory.isSet = true }
        return LevelNoticeKeeper(mark: mark, isNewInstall: isNewInstall)
    }

    private func store(adding sessions: [PlayedSession] = DemoLevelNotice.sessions) throws -> CharacterStore {
        let repository = InMemoryCharacterRepository()
        try repository.saveSnapshot(DemoAccount.snapshot(adding: sessions))
        let store = CharacterStore(repository: repository) { throw CancellationError() }
        store.load()
        return store
    }

    @Test func itComesUntilItWasOnTheScreen() throws {
        let (first, store) = (keeper(), try store())
        #expect(first.notice(for: store)?.characters.map(\.name) == ["Pip Underbough"])
        #expect(!memory.isSet && first.notice(for: store) != nil)
        first.appeared()
        #expect(memory.isSet && first.notice(for: store) == nil)
        #expect(!keeper().isDue)
    }

    @Test func withNothingToListItIsDoneAtOnce() throws {
        let store = try store(adding: [])
        #expect(keeper().notice(for: store) == nil && memory.isSet)
    }

    @Test func aNewInstallShowsNothing() throws {
        let store = try store()
        #expect(keeper(isNewInstall: true).notice(for: store) == nil && memory.isSet)
    }

    @Test func withoutAnAccountItWaits() {
        let empty = CharacterStore(repository: InMemoryCharacterRepository()) { throw CancellationError() }
        #expect(keeper().notice(for: empty) == nil && !memory.isSet)
    }

    /// Back in the list after a choice, the session is gone from it, and an empty list says so.
    @Test func aSessionThePlayerLetsCountLeavesTheList() throws {
        let store = try store()
        let played = try #require(DemoLevelNotice.sessions.first)
        store.update("123456-2002") { $0.wealth.creditTimings[played.keyWithinCharacter] = "whenPlayed" }
        let notice = LevelNotice(for: store)
        #expect(notice.isEmpty && notice.title == "Nothing Left to Check" && notice.advice.isEmpty)
        #expect(notice.introduction == "Every session here counts as it did before.")
    }

    /// The player's choices are missing then, so the comparison would be wrong.
    @Test func withoutTheSettingsItWaitsForAnotherLaunch() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let repository = FileCharacterRepository(folder: folder)
        try repository.saveSnapshot(DemoAccount.snapshot(adding: DemoLevelNotice.sessions))
        try repository.saveSettings(["123456-2002": CharacterSettings()])
        let files = try #require(FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil))
        for case let file as URL in files where file.path.contains("ettings") && !file.hasDirectoryPath {
            try Data("not JSON".utf8).write(to: file)
        }
        let store = CharacterStore(repository: repository) { throw CancellationError() }
        store.load()
        try #require(!store.canSaveSettings && store.lastRefresh != nil)
        #expect(keeper().notice(for: store) == nil && !memory.isSet)
    }

    /// A window that drops the first requests, and is busy for a while.
    @MainActor
    private final class FakeWindow {
        var requestsToDrop = 0
        var busyFor = 0
        private(set) var requests = 0
        private(set) var isShowing = false
        /// Told when the notice comes on the screen, and at each wait.
        var appeared: () -> Void = { /* Nobody asked. */ }
        var waited: () -> Void = { /* Nobody asked. */ }

        var window: LevelNoticeKeeper.Window {
            LevelNoticeKeeper.Window(
                isBusy: { self.busyFor > 0 }, show: show, isShowing: { self.isShowing },
                wait: { _ in
                    self.busyFor -= 1
                    self.waited()
                })
        }

        private func show(_ notice: LevelNotice?) {
            guard notice != nil else { return }
            requests += 1
            guard requests > requestsToDrop else { return }
            isShowing = true
            appeared()
        }
    }

    /// The system dropped the request once, on an iPhone just after launch.
    @Test(arguments: [0, 1, 3])
    func itAsksAgainUntilItIsOnTheScreen(dropped: Int) async throws {
        let (keeper, fake) = (keeper(), FakeWindow())
        fake.requestsToDrop = dropped
        fake.appeared = keeper.appeared
        try await keeper.bringUp(for: try store(), on: fake.window)
        #expect(fake.isShowing && fake.requests == dropped + 1 && memory.isSet)
    }

    @Test func itWaitsForAnotherSheetToClose() async throws {
        let fake = FakeWindow()
        fake.busyFor = 5
        try await keeper().bringUp(for: try store(), on: fake.window)
        #expect(fake.isShowing && fake.requests == 1 && fake.busyFor <= 0)
    }

    /// While this window waits for another one's sheet, the player sees the notice in that one.
    @Test func aNoticeSeenInAnotherWindowDoesNotComeAgain() async throws {
        let fake = FakeWindow()
        fake.busyFor = 3
        fake.waited = { [memory] in memory.isSet = true }
        try await keeper().bringUp(for: try store(), on: fake.window)
        #expect(fake.requests == 0 && !fake.isShowing)
    }

    @Test func theMarkIsKeptOnTheDevice() throws {
        let name = "LevelNoticeKeeperTests"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let mark = LevelNoticeKeeper.Mark.kept(in: defaults)
        let first = LevelNoticeKeeper(mark: mark, isNewInstall: false)
        #expect(first.isDue)
        first.appeared()
        #expect(!LevelNoticeKeeper(mark: mark, isNewInstall: false).isDue)
    }
}
