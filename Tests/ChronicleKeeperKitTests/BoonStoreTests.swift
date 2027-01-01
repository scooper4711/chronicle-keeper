import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

private let storedPDF = Data("%PDF-1.4 a boon".utf8)
private let paizo = URL(fileURLWithPath: "/")

private func temporaryBoonFolder() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("boon-store-tests-\(UUID().uuidString)")
}

/// Counts the PDFs it hands out; boons whose reward ends in "locked" have none.
private final class CountingBoonSource: BoonSource, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [String] = []
    var requests: [String] { lock.withLock { asked } }

    func pdf(for boon: Boon) async throws -> Data? {
        lock.withLock { asked.append(boon.id) }
        return boon.id.hasSuffix("locked") ? nil : storedPDF
    }
}

/// Ends each download the way a sign-in does when the user signs in anew meanwhile.
private struct CanceledBoonSource: BoonSource {
    func pdf(for _: Boon) async throws -> Data? { throw CancellationError() }
}

/// Hands out a PDF for each boon only once let go, so a test can look at the store while the downloads wait.
private final class GatedBoonSource: BoonSource, @unchecked Sendable {
    private let lock = NSLock()
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var isOpen = false
    private var asked = 0
    var requests: Int { lock.withLock { asked } }

    func pdf(for _: Boon) async throws -> Data? {
        await withCheckedContinuation { continuation in
            let goes = lock.withLock { () -> Bool in
                asked += 1
                if isOpen { return true }
                waiting.append(continuation)
                return false
            }
            if goes { continuation.resume() }
        }
        try Task.checkCancellation()
        return storedPDF
    }

    func open() {
        let held = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            isOpen = true
            defer { waiting = [] }
            return waiting
        }
        held.forEach { $0.resume() }
    }
}

/// The Boons tab's list: `first` on the first read, `later` on every read after it.
private final class BoonListReads: @unchecked Sendable {
    private let lock = NSLock()
    private let first: [Boon]
    private let later: [Boon]
    private var reads = 0

    init(first: [Boon], later: [Boon]) {
        self.first = first
        self.later = later
    }

    func next() -> [Boon] {
        lock.withLock {
            reads += 1
            return reads == 1 ? first : later
        }
    }
}

@MainActor
struct BoonStoreTests {
    private func boon(_ name: String, reward: String) -> Boon {
        var fields = BoonFields()
        fields.characterName = "Valeria Stonebrook"
        fields.name = name
        fields.downloadURL = URL(string: "https://paizo.com/b?character=c1&reward=\(reward)") ?? paizo
        return Boon(fields: fields)
    }

    private func store(boons: [Boon]) -> CharacterStore {
        let plain = SnapshotFactory.snapshot()
        let snapshot = AccountSnapshot(
            characters: plain.characters, sessions: plain.sessions, boons: boons, fetchedAt: plain.fetchedAt)
        return CharacterStore(repository: InMemoryCharacterRepository()) { snapshot }
    }

    @Test func aDownloadCanceledByANewSignInSaysNothing() async throws {
        let store = store(boons: [boon("Wayfinder", reward: "r1")])
        let library = BoonLibrary(folder: temporaryBoonFolder())
        await store.useBoonDownloads(BoonDownloads(library: library, source: CanceledBoonSource()))
        await store.refresh()
        await store.waitForBoons()
        #expect(store.boonFiles.isEmpty)
        #expect(store.errorMessage == nil)
    }

    @Test func aRefreshDownloadsEachMissingBoonOnce() async throws {
        let boons = [boon("Wayfinder", reward: "r1"), boon("Secret", reward: "r2locked")]
        let store = store(boons: boons)
        let source = CountingBoonSource()
        await store.useBoonDownloads(BoonDownloads(library: BoonLibrary(folder: temporaryBoonFolder()), source: source))
        await store.refresh()
        await store.waitForBoons()
        #expect(store.boonFiles.keys.sorted() == ["c1/r1"])
        #expect(store.unavailableBoons == ["c1/r2locked"])
        #expect(store.roster.boons(for: "123456-2001").count == 2)
        await store.refresh()
        await store.waitForBoons()
        #expect(source.requests.filter { $0 == "c1/r1" }.count == 1)
    }

    /// A new user may have hundreds of boons: the refresh ends with the account read, and they download after it,
    /// with their own count for the status bar.
    @Test func boonsDownloadAfterTheRefreshEndsWithTheirOwnCount() async throws {
        let boons = [boon("Wayfinder", reward: "r1"), boon("Map", reward: "r2"), boon("Lantern", reward: "r3")]
        let store = store(boons: boons)
        let source = GatedBoonSource()
        store.boonDownloads = BoonDownloads(library: BoonLibrary(folder: temporaryBoonFolder()), source: source)
        await store.refresh()
        #expect(!store.isRefreshing)
        #expect(store.isDownloadingBoons)
        #expect(store.boonDownload == BoonDownloadCount(done: 0, total: 3))
        #expect(store.boonFiles.isEmpty)
        source.open()
        await store.waitForBoons()
        #expect(store.boonFiles.count == 3)
        #expect(store.boonDownload == nil && !store.isDownloadingBoons)
    }

    @Test func aRefreshDuringTheDownloadsStartsNoSecondRun() async throws {
        let store = store(boons: [boon("Wayfinder", reward: "r1"), boon("Map", reward: "r2")])
        let source = GatedBoonSource()
        store.boonDownloads = BoonDownloads(library: BoonLibrary(folder: temporaryBoonFolder()), source: source)
        await store.refresh()
        await store.refresh()
        source.open()
        await store.waitForBoons()
        #expect(source.requests == 2)
    }

    /// The run under way works from the boons it started with: one a refresh brings meanwhile waits for it to end.
    @Test func aBoonARefreshBringsDuringTheDownloadsFollowsThem() async throws {
        let first = [boon("Wayfinder", reward: "r1")]
        let later = first + [boon("Map", reward: "r2")]
        let plain = SnapshotFactory.snapshot()
        let reads = BoonListReads(first: first, later: later)
        let store = CharacterStore(repository: InMemoryCharacterRepository()) {
            AccountSnapshot(characters: plain.characters, sessions: plain.sessions, boons: reads.next(),
                            fetchedAt: plain.fetchedAt)
        }
        let source = GatedBoonSource()
        store.boonDownloads = BoonDownloads(library: BoonLibrary(folder: temporaryBoonFolder()), source: source)
        await store.refresh()
        await store.refresh()
        source.open()
        while store.isDownloadingBoons { await store.waitForBoons() }
        #expect(store.boonFiles.keys.sorted() == ["c1/r1", "c1/r2"])
        #expect(source.requests == 2)
    }

    @Test func signingOutStopsTheDownloadsAndKeepsNothingMore() async throws {
        let store = store(boons: [boon("Wayfinder", reward: "r1"), boon("Map", reward: "r2")])
        let source = GatedBoonSource()
        store.boonDownloads = BoonDownloads(library: BoonLibrary(folder: temporaryBoonFolder()), source: source)
        await store.refresh()
        let downloads = try #require(store.boonFetch)
        store.signOut()
        #expect(store.boonDownload == nil && !store.isDownloadingBoons)
        source.open()
        await downloads.value
        #expect(store.boonFiles.isEmpty && store.errorMessage == nil)
    }

    @Test func aPDFAlreadyInTheLibraryIsNotDownloaded() async throws {
        let wayfinder = boon("Wayfinder", reward: "r1")
        let library = BoonLibrary(folder: temporaryBoonFolder())
        try library.save(storedPDF, to: try #require(library.fileURLs(for: [wayfinder])[wayfinder.id]))
        let store = store(boons: [wayfinder])
        let source = CountingBoonSource()
        await store.refresh()
        await store.useBoonDownloads(BoonDownloads(library: library, source: source))
        #expect(source.requests.isEmpty)
        #expect(store.boonFiles[wayfinder.id] != nil)
    }

    @Test func signingOutForgetsTheBoonFiles() async {
        let store = store(boons: [boon("Wayfinder", reward: "r1")])
        await store.useBoonDownloads(
            BoonDownloads(library: BoonLibrary(folder: temporaryBoonFolder()), source: CountingBoonSource()))
        await store.refresh()
        store.signOut()
        #expect(store.boonFiles.isEmpty && store.roster.characters.isEmpty)
    }
}
