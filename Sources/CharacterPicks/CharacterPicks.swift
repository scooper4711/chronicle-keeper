import Foundation

/// Takes a character picked in a window of its own, such as "Who can play…?" on the Mac, to the main window the
/// player used last (#305). It knows the main windows only by an identifier and what each does with a pick.
@MainActor
public final class CharacterPicks {
    private struct MainWindow {
        let id: UUID
        let show: (String) -> Void
    }

    /// The open main windows, the one used last at the end.
    private var windows: [MainWindow] = []
    /// A pick made while no main window was open, for the next one that opens.
    private var waiting: String?

    public init() { /* No window is open yet. */ }

    /// A main window opened, or the player came back to it: picks go to it from now on. It gets the pick that waits
    /// for a window, if there is one.
    public func use(_ id: UUID, show: @escaping (String) -> Void) {
        windows.removeAll { $0.id == id }
        windows.append(MainWindow(id: id, show: show))
        guard let character = waiting else { return }
        waiting = nil
        show(character)
    }

    /// A main window closed. Only that one goes: the others stay, in the order they were used.
    public func close(_ id: UUID) {
        windows.removeAll { $0.id == id }
    }

    /// Shows the character in the main window used last. With none open, the pick waits, and `openWindow` has to
    /// open one.
    public func pick(_ character: String, openWindow: () -> Void) {
        if let window = windows.last {
            window.show(character)
        } else {
            waiting = character
            openWindow()
        }
    }
}
