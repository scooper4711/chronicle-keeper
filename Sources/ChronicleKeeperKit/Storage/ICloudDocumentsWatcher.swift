import Foundation

/// Tells the app when iCloud Drive adds, changes or removes a file in the app's iCloud documents, such as a chronicle
/// sheet photographed on another device (#19). Without it, such a sheet stays hidden until the app is launched again.
///
/// It watches with a metadata query, which also hears of files that are still only in the cloud. A burst of changes,
/// such as a sync that brings several sheets, is told once, after the burst.
@MainActor
public final class ICloudDocumentsWatcher {
    private let pause: Duration
    private let onChange: @MainActor () -> Void
    private let query = NSMetadataQuery()
    private var observers: [any NSObjectProtocol] = []
    /// The change waiting for the burst to end; tests wait on it.
    private(set) var pending: Task<Void, Never>?

    /// Makes a watcher that hasn't started; `onChange` runs on the main actor after each burst of changes.
    public init(pause: Duration = .milliseconds(500), onChange: @escaping @MainActor () -> Void) {
        self.pause = pause
        self.onChange = onChange
    }

    isolated deinit {
        stop()
    }

    /// Starts watching every file in the app's iCloud documents. A path test would miss files whose path iCloud
    /// spells otherwise (`/private/var` for `/var`), and looking again is cheap, so a change to a boon may as well set
    /// it off too.
    public func start() {
        guard observers.isEmpty else { return }
        query.searchScopes = [NSMetadataQueryUbiquitousDocumentsScope]
        query.predicate = NSPredicate(format: "%K LIKE %@", NSMetadataItemFSNameKey, "*")
        query.operationQueue = .main
        let center = NotificationCenter.default
        for name in [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate] {
            observers.append(center.addObserver(forName: name, object: query, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.changed() }
            })
        }
        query.start()
    }

    /// Stops watching, and drops a change that hasn't been told yet.
    public func stop() {
        query.stop()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        pending?.cancel()
        pending = nil
    }

    /// Runs `onChange` once the changes stop arriving: each call within the pause puts it off again.
    func changed() {
        pending?.cancel()
        pending = Task { [pause, onChange] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled else { return }
            onChange()
        }
    }
}
