import Foundation

/// Where the sync ledger is kept, and what happens when it can't be read (#232).
struct SyncLedgerFile: Sendable {
    let url: URL

    /// The ledger to sync with, and whether it is a fresh one in place of one that didn't decode.
    struct Opened: Sendable {
        let ledger: SyncLedger
        let startedOver: Bool
    }

    /// Where a ledger that didn't decode is kept: the latest one only.
    var setAside: URL {
        url.deletingLastPathComponent().appendingPathComponent("sync-state-unreadable.json")
    }

    /// The saved ledger, or an empty one when none was saved. One that doesn't decode is set aside, and a fresh one
    /// takes its place. Throws, and leaves the file alone, when its bytes can't be read now: they may be later, as
    /// after the first unlock of an iPhone that restarted.
    func open() throws -> Opened {
        guard let data = try savedData() else { return Opened(ledger: SyncLedger(), startedOver: false) }
        do {
            return Opened(ledger: try JSONDecoder().decode(SyncLedger.self, from: data), startedOver: false)
        } catch {
            try startOver(from: data)
            return Opened(ledger: SyncLedger(), startedOver: true)
        }
    }

    func write(_ ledger: SyncLedger) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(ledger).write(to: url, options: .atomic)
    }

    private func savedData() throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw SettingsSyncError(failure: "Reading what was last synced failed. \(error.localizedDescription)")
        }
    }

    private func startOver(from unreadable: Data) throws {
        do {
            try unreadable.write(to: setAside, options: .atomic)
            try write(SyncLedger())
        } catch {
            throw SettingsSyncError(failure: "Starting over failed. \(error.localizedDescription)")
        }
    }
}
