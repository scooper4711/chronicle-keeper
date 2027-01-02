import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Sheets that iCloud Drive brings or takes away while the app is running (#19).
@MainActor
struct ChronicleArrivalTests {
    private let number = "123456-2001"
    private let session = SessionFactory.session()
    private let sheet = Data("%PDF-1.4".utf8)
    private let library = ChronicleLibrary(
        folder: FileManager.default.temporaryDirectory.appendingPathComponent("chronicle-arrival-\(UUID().uuidString)"))

    private func readStore() async -> CharacterStore {
        let store = CharacterStore(repository: InMemoryCharacterRepository()) { SnapshotFactory.snapshot() }
        await store.refresh()
        store.useChronicleLibrary(library)
        return store
    }

    private var sheetURL: URL { library.fileURL(characterNumber: number, session: session) }

    @Test func aSheetFromAnotherDeviceShowsOnceTheStoreLooksAgain() async throws {
        let store = await readStore()
        try library.save(sheet, to: sheetURL)
        #expect(store.chronicleFiles[session.id] == nil)
        store.locateChronicleFiles()
        #expect(store.chronicleFiles[session.id] == sheetURL)
    }

    @Test func aSheetRemovedOnAnotherDeviceGoesOnceTheStoreLooksAgain() async throws {
        try library.save(sheet, to: sheetURL)
        let store = await readStore()
        #expect(store.chronicleFiles[session.id] == sheetURL)
        try FileManager.default.removeItem(at: sheetURL)
        store.locateChronicleFiles()
        #expect(store.chronicleFiles[session.id] == nil)
    }

    @Test func anotherDevicesSettingsMakeTheStoreLookAgain() async throws {
        let store = await readStore()
        try library.save(sheet, to: sheetURL)
        store.applyRemote([number: CharacterSettings(notes: "from another device")])
        #expect(store.chronicleFiles[session.id] == sheetURL)
    }
}

/// The watcher tells a burst of changes once, after the burst.
@MainActor
struct ICloudDocumentsWatcherTests {
    @Test func aBurstOfChangesIsToldOnce() async {
        var told = 0
        let watcher = ICloudDocumentsWatcher(pause: .milliseconds(20)) { told += 1 }
        watcher.changed()
        watcher.changed()
        watcher.changed()
        await watcher.pending?.value
        #expect(told == 1)
    }

    @Test func stoppingDropsAChangeNotYetTold() async {
        var told = 0
        let watcher = ICloudDocumentsWatcher(pause: .milliseconds(20)) { told += 1 }
        watcher.changed()
        let pending = watcher.pending
        watcher.stop()
        await pending?.value
        #expect(told == 0)
        #expect(watcher.pending == nil)
    }
}

/// A sheet kept on another device ahead of its report arrives through syncing, its PDF through iCloud Drive (#19).
@MainActor
struct RemoteSheetAdoptionTests: UnreportedStoreTesting {
    @Test func aSheetForAnAdventurePaizoListsIsFiledWhenItsSettingsArrive() async throws {
        let library = library()
        let pendingFile = ChronicleLibrary.pendingFile(characterNumber: valeria, id: "a")
        try library.save(pdf, to: try #require(library.pendingURL(pendingFile)))
        let store = await store(AccountBox(), library: library)
        let reading = UnreportedFactory.reading(code: "6-04") { $0.pendingFile = pendingFile }
        store.applyRemote([valeria: UnreportedFactory.settings(["a": reading])])
        let listed = SessionFactory.session()
        #expect(try record(valeria, in: store).unreportedCount == 0)
        #expect(store.chronicleFiles == [listed.id: library.fileURL(characterNumber: valeria, session: listed)])
    }
}
