import Foundation

/// What the user kept for a session follows it when paizo.com moves it to another character (#55).
extension CharacterStore {
    /// Files the reading, gold, correction and Replay of each moved session under the character paizo.com now lists
    /// it for, and points the purchases linked to its sheet there. A session that has a sheet there already keeps
    /// it, and the old one stays where it was. Purchases stay in the old character's ledger, which lists them last
    /// (R5.8). The PDF follows when the library is next looked through (`locatedFiles`).
    func followMovedSessions() {
        guard canSaveSettings else { return }
        roster.characters.forEach(fileUnderFullNumbers)
        MovedSessions.find(in: roster.characters).forEach(follow)
    }

    /// Files what was kept under "event#0" under the session whose long number read as 0 before #116, with the
    /// purchases bought, sold or linked after it. The PDF follows when the library is next looked through.
    private func fileUnderFullNumbers(_ record: CharacterRecord) {
        for numbered in NumberedSessions.find(in: record) {
            let key = numbered.session.keyWithinCharacter
            update(record.id) { settings in
                if let transfer = settings.takeSession(numbered.from) {
                    settings.file(transfer, under: numbered.session)
                }
                settings.wealth.movePurchases(from: numbered.from, to: key)
            }
            let old = AccessLink.chronicleID(characterNumber: record.id, sessionKey: numbered.from)
            relink(from: old, to: AccessLink(session: numbered.session, of: record))
        }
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
