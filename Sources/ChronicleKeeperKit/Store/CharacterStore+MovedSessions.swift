import Foundation

/// What the user kept for a session follows it when paizo.com moves it to another character (#55).
extension CharacterStore {
    /// Files the reading, gold, correction and Replay of each moved session under the character paizo.com now lists
    /// it for, and points the purchases linked to its sheet there. A session that has a sheet there already keeps
    /// it, and the old one stays where it was. Purchases stay in the old character's ledger, which lists them last
    /// (R5.8). The PDF follows when the library is next looked through (`locatedFiles`).
    func followMovedSessions() {
        guard canSaveSettings else { return }
        MovedSessions.find(in: roster.characters).forEach(follow)
    }

    private func follow(_ moved: MovedSession) {
        let hasTwoSheets = settings(for: moved.from).wealth.sheetReadings[moved.key] != nil
            && settings(for: moved.to).wealth.sheetReadings[moved.key] != nil
        guard !hasTwoSheets else { return }
        var taken: SheetTransfer?
        update(moved.from) { taken = $0.takeSession(moved.key) }
        guard let transfer = taken else { return }
        update(moved.to) { $0.file(transfer, under: moved.session) }
        relink(PendingSheetMatcher.Match(sheet: moved.session, from: moved.from, session: moved.session, to: moved.to))
    }
}
