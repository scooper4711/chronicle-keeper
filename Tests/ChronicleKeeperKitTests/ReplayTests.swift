import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Replays (R2.12, R5.12): a repeat a Replay covers counts normally, one Replay per session.
struct ReplayTests {
    private typealias Factory = DuplicateFactory

    private let wheels = "#6-08: Upon Wheels and Rime"

    private func settings(replaying days: [Int], of sessions: [PlayedSession]) -> CharacterSettings {
        var settings = CharacterSettings()
        for session in sessions where days.contains(session.sessionNumber) {
            settings.wealth.replays[session.keyWithinCharacter] = true
        }
        return settings
    }

    @Test func aReplayMakesARepeatCount() throws {
        let sessions = [Factory.session(wheels, day: 1), Factory.session(wheels, day: 2, isGameMaster: true)]
        let record = Factory.record(sessions, settings: settings(replaying: [2], of: sessions))
        let replayed = try #require(Factory.progress(on: 2, of: record))
        #expect(replayed.duplicate != nil && replayed.isReplayed && replayed.counts)
        #expect(replayed.xpLost == 0)
        #expect(record.level.xp == 8)
    }

    /// Stephen's Drul Goodboy: three credits for one intro need two Replays; one covers only its own session.
    @Test func oneReplayCoversOneSession() {
        let intro = "Intro to the Year of Battle’s Spark—Enough is Enough"
        let sessions = (1...3).map { Factory.session(intro, day: $0, isGameMaster: true) }
        let record = Factory.record(sessions, settings: settings(replaying: [2], of: sessions))
        #expect(record.sessions.map(\.session.sessionNumber) == [3, 2, 1])
        #expect(record.sessions.map { $0.counts } == [false, true, true])
        #expect(record.sessions.map { $0.isReplayed } == [false, true, false])
        #expect(record.level.xp == 8)
    }

    @Test func aReplayOnASessionThatIsNoRepeatChangesNothing() throws {
        let sessions = [Factory.session(wheels, day: 1)]
        let record = Factory.record(sessions, settings: settings(replaying: [1], of: sessions))
        let first = try #require(record.sessions.first)
        #expect(first.duplicate == nil && !first.isReplayed && first.counts)
    }

    @Test func onlyARepeatNoReplayCoversLocksItsLedgerGroup() {
        let sessions = [Factory.session(wheels, day: 1), Factory.session(wheels, day: 2)]
        let locked = WealthLedger(record: Factory.record(sessions)).groups.map { $0.isLocked }
        #expect(locked == [false, false, true])
        let replayed = Factory.record(sessions, settings: settings(replaying: [2], of: sessions))
        #expect(WealthLedger(record: replayed).groups.allSatisfy { !$0.isLocked })
    }

    @Test func replaysAreKeptWithTheLedgerAndLeftOutWhileEmpty() throws {
        var wealth = CharacterWealth()
        let empty = try #require(String(bytes: JSONEncoder().encode(wealth), encoding: .utf8))
        #expect(!empty.contains("replays"))
        wealth.replays["1234#2"] = true
        let read = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(read.replays == ["1234#2": true])
    }

    @Test func replaysMergePerSession() {
        let ancestor = CharacterWealth()
        var local = ancestor
        local.replays["a"] = true
        var remote = ancestor
        remote.replays["b"] = true
        #expect(WealthMerge.merge(local: local, remote: remote, ancestor: ancestor).replays == ["a": true, "b": true])
    }

    /// An unreported sheet's Replay follows it to the session paizo.com reports for it (R1.15).
    @Test func aReplayFollowsAnUnreportedSheetToItsSession() {
        var settings = UnreportedFactory.settings(["a": UnreportedFactory.reading()])
        settings.wealth.replays[UnreportedSheet.key("a")] = true
        let reported = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.adopt(UnreportedSheet.key("a"), as: reported, pendingFile: "")
        #expect(settings.wealth.replays == [reported.keyWithinCharacter: true])
    }
}

/// Covering a repeat with a Replay, and taking it off, from the session's details.
@MainActor
struct ReplayStoreTests: UnreportedStoreTesting {
    @Test func useAndRemoveAReplay() async throws {
        let wheels = "#6-08: Upon Wheels and Rime"
        let account = AccountBox(sessions: [
            DuplicateFactory.session(wheels, day: 1), DuplicateFactory.session(wheels, day: 2, isGameMaster: true)])
        let store = await store(account)
        let repeated = try #require(try record(valeria, in: store).sessions.first { !$0.counts })
        store.useReplay(for: repeated.session, characterNumber: valeria)
        #expect(try record(valeria, in: store).sessions.allSatisfy { $0.counts })
        store.removeReplay(from: repeated.session, characterNumber: valeria)
        #expect(try record(valeria, in: store).sessions.filter { !$0.counts }.count == 1)
    }
}
