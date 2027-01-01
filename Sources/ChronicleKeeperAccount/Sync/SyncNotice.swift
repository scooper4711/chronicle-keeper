/// What the user must know about syncing, for an alert. The words are the app's (`SyncNotice.message`).
public enum SyncNotice: Sendable {
    /// What was last synced couldn't be read (`SettingsSync.startedOver`).
    case startedOver
    /// The user deleted the app's iCloud data. Said once for each pause.
    case paused
}

/// Syncing waits for the user, who deleted the app's iCloud data (#300): whether they closed the alert that says so.
/// One that never came up, as over another sheet or before the app was quit, is said at the next launch.
enum SyncPause: String, Codable, Sendable {
    case unsaid, said
}
