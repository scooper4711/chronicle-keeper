import Foundation

/// Starting to sync, and starting again after a file couldn't be read.
extension AccountSession {
    /// Makes the syncing; nil when the build or iCloud doesn't allow it. Throws when a file it needs can't be read.
    typealias SyncStarter = @MainActor (CharacterStore, URL) async throws -> SettingsSync?

    /// Starts syncing the user's data through iCloud, when the build and the device allow it.
    public func startSync(portraits: PortraitStore) async {
        await startSync(with: Self.starter(portraits))
    }

    /// Tries again when a file couldn't be read, now that the app is in front: iOS may have started it in the
    /// background after a restart, when its files stay locked until the first unlock.
    public func retrySync(portraits: PortraitStore) async {
        await retrySync(with: Self.starter(portraits))
    }

    /// Whether the other devices' changes are in, or none will come as nothing syncs here.
    public func hasOtherDevicesChanges() async -> Bool {
        guard let sync else { return hasTriedSync }
        return await sync.hasFetched
    }

    /// Turns syncing on again after the user deleted the app's iCloud data: everything here goes up anew.
    public func resumeSync() async {
        await sync?.resume()
    }

    private func pauseChanged(to pause: SyncPause?) {
        isSyncPaused = pause != nil
        if pause == .unsaid { syncNotice = .paused }
        // An alert that still waits for a sheet to close would say what is no longer so.
        if pause == nil, syncNotice == .paused { syncNotice = nil }
    }

    /// The user read the alert and closed it.
    public func closeSyncNotice() async {
        let closed = syncNotice
        syncNotice = nil
        if closed == .paused { await sync?.pauseSaid() }
    }

    func startSync(with start: SyncStarter) async {
        guard sync == nil, !isStartingSync, let folder = live.repository.folder else { return }
        isStartingSync = true
        defer { (isStartingSync, hasTriedSync) = (false, true) }
        do {
            sync = try await start(liveStore, folder)
            if sync?.startedOver == true { syncNotice = .startedOver }
            await sync?.followPause { [weak self] in self?.pauseChanged(to: $0) }
        } catch {
            syncRefusal = error.localizedDescription
            // The store already says so when it is the settings that can't be read.
            if liveStore.canSaveSettings { liveStore.reportFailure(error) }
        }
    }

    func retrySync(with start: SyncStarter) async {
        guard let refusal = syncRefusal, !isStartingSync else { return }
        syncRefusal = nil
        if !liveStore.canSaveSettings {
            liveStore.load()
        } else if liveStore.errorMessage == refusal {
            liveStore.errorMessage = nil
        }
        await startSync(with: start)
    }

    private static func starter(_ portraits: PortraitStore) -> SyncStarter {
        { try await SettingsSync.start(store: $0, portraits: portraits, folder: $1) }
    }
}
