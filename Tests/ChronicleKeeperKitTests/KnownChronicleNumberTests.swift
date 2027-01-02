import ChronicleKeeperDemo
import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// The Chronicle number a player typed (#308): what it does to a character's history, and where it is kept.
struct KnownChronicleNumberTests {
    private static let day = Date(timeIntervalSince1970: 1_780_000_000)
    private let pathfinder = ProgressCalculator(campaign: .pathfinder2)
    /// Two sessions of one day. Without numbers the lower one counts first (#54).
    private let higher = SessionFactory.session(
        title: "#6-10: Higher", summary: "A Pathfinder Society Scenario designed for 2nd- through 5th-level characters",
        date: day, sessionNumber: 7)
    private let lower = SessionFactory.session(title: "#6-11: Lower", date: day, sessionNumber: 8)
    private let earlier = SessionFactory.session(
        title: SessionFactory.scenarioTitle(1), date: day.addingTimeInterval(-86_400), sessionNumber: 1)

    private func settings(_ numbers: [(PlayedSession, Int)]) -> CharacterSettings {
        var settings = CharacterSettings()
        for (session, number) in numbers { settings.wealth.chronicleNumbers[session.keyWithinCharacter] = number }
        return settings
    }

    // MARK: - History

    @Test func everyChronicleIsCountedOldestFirst() {
        let history = pathfinder.history(of: [lower, higher, earlier], settings: CharacterSettings())
        #expect(history.map(\.session.sessionNumber) == [7, 8, 1])
        #expect(history.map(\.chronicleNumber) == [3, 2, 1])
        #expect(history.allSatisfy { $0.knownNumber == nil && $0.countedAfterNumber == nil })
    }

    @Test func knownNumbersSettleTheDayAndTheSessionKnowsWhy() {
        let history = pathfinder.history(of: [lower, higher, earlier], settings: settings([(higher, 2), (lower, 3)]))
        #expect(history.map(\.session.sessionNumber) == [8, 7, 1])
        #expect(history.map(\.countedAfterNumber) == [2, nil, nil])
        #expect(history.map(\.chronicleNumber) == [3, 2, 1])
    }

    @Test func aNumberNeverBeatsTheDate() {
        let history = pathfinder.history(of: [lower, earlier], settings: settings([(lower, 1), (earlier, 9)]))
        #expect(history.map(\.session.sessionNumber) == [8, 1])
        #expect(history.map(\.chronicleNumber) == [1, 9])
    }

    @Test func sessionsWithoutADateAreOneDay() {
        let first = SessionFactory.session(title: "#6-10: First", date: nil, sessionNumber: 3)
        let second = SessionFactory.session(title: "#6-11: Second", date: nil, sessionNumber: 4)
        let plain = pathfinder.history(of: [second, first], settings: CharacterSettings())
        let numbered = pathfinder.history(of: [second, first], settings: settings([(first, 2), (second, 1)]))
        #expect(plain.map(\.session.sessionNumber) == [4, 3])
        #expect(numbered.map(\.session.sessionNumber) == [3, 4])
    }

    @Test func aRepeatHasNoNumberUntilAReplayCoversIt() throws {
        let again = SessionFactory.session(
            title: SessionFactory.scenarioTitle(1), date: Self.day.addingTimeInterval(86_400), sessionNumber: 9)
        var replayed = CharacterSettings()
        replayed.wealth.replays[again.keyWithinCharacter] = true
        let sessions = [again, lower, earlier]
        #expect(pathfinder.history(of: sessions, settings: CharacterSettings()).map(\.chronicleNumber) == [nil, 2, 1])
        #expect(pathfinder.history(of: sessions, settings: replayed).map(\.chronicleNumber) == [3, 2, 1])
    }

    /// Without a number somebody typed, no session has moved and the count is 1, 2, 3.
    @Test func withoutTypedNumbersNoDemoSessionMoves() {
        let account = DemoAccount.snapshot()
        let roster = CharacterRoster(summaries: account.characters, sessions: account.sessions, settings: [:])
        #expect(!roster.characters.isEmpty)
        for record in roster.characters {
            #expect(record.sessions.allSatisfy { $0.countedAfterNumber == nil })
            let counted = record.sessions.reversed().compactMap(\.chronicleNumber)
            #expect(counted == Array(1...max(counted.count, 1)).prefix(counted.count).map { $0 })
        }
    }

    // MARK: - Storage

    @Test func aLedgerWithoutNumbersIsSavedAsBefore() throws {
        let saved = try String(bytes: JSONEncoder().encode(CharacterWealth()), encoding: .utf8)
        #expect(saved?.contains("chronicleNumbers") == false)
    }

    @Test func aNumberIsSavedAndReadBack() throws {
        let wealth = settings([(lower, 12)]).wealth
        let read = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(read == wealth)
    }

    @Test func aNumberNoChronicleCanHaveReadsAsNone() throws {
        let saved = #"{"earned":{},"purchases":{},"chronicleNumbers":{"a":0,"b":-3,"c":1000,"d":999}}"#
        let read = try JSONDecoder().decode(CharacterWealth.self, from: Data(saved.utf8))
        #expect(read.chronicleNumbers == ["d": 999])
    }

    @Test func numbersTypedOnTwoDevicesBothSurvive() {
        let ancestor = CharacterWealth()
        var (local, remote) = (ancestor, ancestor)
        local.chronicleNumbers["a"] = 1
        remote.chronicleNumbers["b"] = 2
        let merged = WealthMerge.merge(local: local, remote: remote, ancestor: ancestor)
        #expect(merged.chronicleNumbers == ["a": 1, "b": 2])
    }

    // MARK: - A session filed elsewhere

    @Test func aMovedSessionTakesItsNumberAlong() {
        var old = settings([(lower, 5)])
        #expect(old.reportedSessionKeys == [lower.keyWithinCharacter])
        let transfer = old.takeSession(lower.keyWithinCharacter)
        #expect(transfer?.chronicleNumber == 5 && old.wealth.chronicleNumbers.isEmpty)
        var new = CharacterSettings()
        if let transfer { new.file(transfer, under: lower) }
        #expect(new.wealth.chronicleNumbers == [lower.keyWithinCharacter: 5])
    }

    @Test func anUnreportedSheetTakesItsNumberToItsSession() {
        let key = UnreportedSheet.key("sheet")
        var settings = CharacterSettings()
        settings.wealth.sheetReadings[key] = SheetReading()
        settings.wealth.chronicleNumbers[key] = 5
        settings.adopt(key, as: lower, pendingFile: "")
        #expect(settings.wealth.chronicleNumbers == [lower.keyWithinCharacter: 5])
    }

    @Test func aNumberTheSessionHasStays() {
        let key = UnreportedSheet.key("sheet")
        var settings = settings([(lower, 6)])
        settings.wealth.sheetReadings[key] = SheetReading()
        settings.wealth.chronicleNumbers[key] = 5
        settings.adopt(key, as: lower, pendingFile: "")
        #expect(settings.wealth.chronicleNumbers == [lower.keyWithinCharacter: 6])
    }
}
