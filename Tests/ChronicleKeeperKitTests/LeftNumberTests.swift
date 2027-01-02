import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// The Chronicle numbers that 1.5.0 leaves behind when it gives a waiting sheet to its session (#308). The record in
/// `Tests/LeftBy150` is what 1.5.0's own code made of one with numbers.
@MainActor
struct LeftNumberTests: UnreportedStoreTesting {
    private static let sample = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "LeftBy150")

    private var account: AccountBox {
        AccountBox(sessions: [
            SessionFactory.session(), reported,
            UnreportedFactory.pipsSession("#6-07: The Made-Up Mine", eventCode: "888")
        ])
    }

    /// The record as 1.5.0 left it, in an app that starts with it.
    private func store(
        _ change: (inout [String: CharacterSettings]) -> Void = { _ in /* As 1.5.0 left it. */ }
    ) async throws -> CharacterStore {
        let repository = InMemoryCharacterRepository()
        var settings = try FileCharacterRepository(folder: Self.sample).loadSettings()
        change(&settings)
        try repository.saveSettings(settings)
        let account = account
        let store = CharacterStore(repository: repository) { account.value }
        store.load()
        await store.refresh()
        store.useChronicleLibrary(library())
        return store
    }

    @Test func the150RecordHasTheNumbersWhereTheSheetsWaited() throws {
        let settings = try FileCharacterRepository(folder: Self.sample).loadSettings()
        #expect(settings[valeria]?.wealth.chronicleNumbers == ["unreported/a": 7, "unreported/b": 8, "unreported/c": 9])
        #expect(settings[valeria]?.wealth.earned["777#2"] == 1_400)
        #expect(settings[pip]?.wealth.earned["888#2"] == 1_500)
    }

    /// Also on another character, where 1.5.0 files a sheet only when the player says so. The third still waits.
    @Test func theNumbersFollowTheirSheets() async throws {
        let store = try await store()
        #expect(store.settings(for: valeria).wealth.chronicleNumbers == ["777#2": 7, "unreported/c": 9])
        #expect(store.settings(for: pip).wealth.chronicleNumbers == ["888#2": 8])
        #expect(try record(valeria, in: store).sessions.contains { $0.chronicleNumber == 7 })
        let before = store.allSettings
        store.locateChronicleFiles()
        #expect(store.allSettings == before)
    }

    @Test func aNumberTheSessionHasStays() async throws {
        let store = try await store { $0["123456-2001"]?.wealth.chronicleNumbers["777#2"] = 12 }
        #expect(store.settings(for: valeria).wealth.chronicleNumbers == ["777#2": 12, "unreported/c": 9])
    }

    @Test func aNumberWhoseSheetIsGoneStaysWhereItIs() async throws {
        let store = try await store { $0["123456-2001"]?.wealth.sheetReadings["777#2"] = nil }
        #expect(store.settings(for: valeria).wealth.chronicleNumbers == ["unreported/a": 7, "unreported/c": 9])
    }

    @Test func twoSessionsFromOneSheetLeaveTheNumberAlone() async throws {
        let store = try await store { all in
            let reading = all["123456-2001"]?.wealth.sheetReadings["777#2"]
            all["123456-2001"]?.wealth.sheetReadings["778#1"] = reading
        }
        #expect(store.settings(for: valeria).wealth.chronicleNumbers["unreported/a"] == 7)
    }

    /// A session that paizo.com moved to another character (#55) keeps its key, and a number 1.5.0 left there follows
    /// like anything else that was kept for it (`MovedSessions`).
    @Test func aNumberLeftUnderAMovedSessionFollowsIt() async throws {
        let store = try await store { all in
            all["123456-2001"]?.wealth.chronicleNumbers = ["888#2": 5]
        }
        #expect(store.settings(for: valeria).wealth.chronicleNumbers == [:])
        #expect(store.settings(for: pip).wealth.chronicleNumbers == ["888#2": 5])
    }

    /// A sync keeps the moved number, whether or not this device has moved it yet.
    @Test func theMergeKeepsTheResult() async throws {
        let ancestor = try FileCharacterRepository(folder: Self.sample).loadSettings()
        let here = try await store().allSettings
        for number in [valeria, pip] {
            let (old, new) = (try #require(ancestor[number]).wealth, try #require(here[number]).wealth)
            #expect(WealthMerge.merge(local: new, remote: new, ancestor: old) == new)
            #expect(WealthMerge.merge(local: old, remote: new, ancestor: old) == new)
        }
    }
}
