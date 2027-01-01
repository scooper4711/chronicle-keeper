import ChronicleKeeperAccount
import ChronicleKeeperKit
import Foundation

/// Bringing the notice up, and making sure that it did.
extension LevelNoticeKeeper {
    /// What the notice needs of the window it comes up in; tests give it a stand-in.
    public struct Window {
        /// Whether a sheet or an alert is up already.
        let isBusy: @MainActor () -> Bool
        /// Asks for the sheet with this notice; nil takes the request back.
        let show: @MainActor (LevelNotice?) -> Void
        /// Whether the notice was on the screen.
        let isShowing: @MainActor () -> Bool
        let wait: @MainActor (Duration) async throws -> Void

        public init(
            isBusy: @escaping @MainActor () -> Bool, show: @escaping @MainActor (LevelNotice?) -> Void,
            isShowing: @escaping @MainActor () -> Bool, wait: @escaping @MainActor (Duration) async throws -> Void
        ) {
            self.isBusy = isBusy
            self.show = show
            self.isShowing = isShowing
            self.wait = wait
        }
    }

    /// Shows the notice that is due once nothing else is up. The system can drop the request without a word, as it did
    /// in a UI test just after launch, so what isn't up after a moment is taken back and asked for again.
    public func bringUp(for store: CharacterStore, on window: Window) async throws {
        while !window.isShowing() {
            while window.isBusy() { try await window.wait(.seconds(1)) }
            // Now, not sooner: meanwhile another window may have shown it, or the player changed something.
            guard let notice = notice(for: store) else { return }
            window.show(notice)
            try await window.wait(.seconds(2))
            guard !window.isShowing() else { return }
            window.show(nil)
            try await window.wait(.seconds(1))
        }
    }
}
