import ChronicleKeeperKit
import SwiftUI

/// What makes a character's page a new one: another character, or a session opened from elsewhere.
struct PageID: Hashable {
    let characterID: CharacterRecord.ID
    let opened: OpenedSession?
}

/// A character's page, starting on the session opened from elsewhere, if any.
struct CharacterPage: View {
    let record: CharacterRecord
    let store: CharacterStore
    @State private var path: [SessionRoute]

    init(record: CharacterRecord, store: CharacterStore, opened: OpenedSession?) {
        self.record = record
        self.store = store
        _path = State(initialValue: opened.map { [$0.route] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $path) { CharacterDetailView(record: record, store: store) }
    }
}
