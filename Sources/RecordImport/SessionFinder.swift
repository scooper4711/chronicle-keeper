import ChronicleKeeperKit
import Foundation
import PublishedAdventures
import RecordFiles

/// Finds which of a character's sessions a line is for, before the chronicle sheets are matched: that matching leaves
/// out a session that has a sheet already, and an import's gold belongs there too.
struct SessionFinder {
    typealias Line = AskedLine<SessionsFile.Row>

    private struct Known {
        let progress: SessionProgress
        let entry: AdventureEntry
        var key: String { progress.session.keyWithinCharacter }
    }

    private let character: CharacterRecord
    private let known: [Known]
    private let now: Date

    init(_ character: CharacterRecord, now: Date) {
        self.character = character
        self.now = now
        known = character.sessions.map { progress in
            let entry = AdventureEntry(reference: progress.session.adventure, campaign: character.campaign)
            return Known(progress: progress, entry: entry)
        }
    }

    /// The change it starts, still without values. A new session has a reading, as one made from a chronicle sheet.
    func change(for line: Line) throws(Stop) -> SessionChange {
        if let key = line.answer.session, let chosen = session(key) { return SessionChange(session: chosen) }
        if let own = session(UnreportedSheet.key(line.ownID)) { return SessionChange(session: own) }
        let adventure = adventure(of: line)
        let entry = AdventureEntry(reference: adventure, campaign: character.campaign)
        if let key = line.row.sessionID.value, let named = known.first(where: { $0.key == key }) {
            guard adventure.title.isEmpty || named.entry.isSameAdventure(as: entry) else {
                throw .waits(.differsFromID(heading: SessionsFile.Heading.scenario.rawValue))
            }
            return SessionChange(session: named.progress.session)
        }
        let plays = adventure.title.isEmpty ? [] : known.filter { $0.entry.isSameAdventure(as: entry) }
        if plays.isEmpty || line.answer.isAnother { return try newSession(for: line, code: entry.code) }
        return SessionChange(session: try nearest(of: plays, to: line.row.date.value).progress.session)
    }

    private func session(_ key: String) -> PlayedSession? {
        known.first { $0.key == key }?.progress.session
    }

    /// By its number, which the title can hold too; by its title when it has none.
    private func adventure(of line: Line) -> AdventureReference {
        let code = line.answer.adventure.flatMap(AdventureCode.code(typed:)) ?? line.row.scenario.value
        let title = code.map(AdventureCode.title(forCode:)) ?? line.row.title.value ?? ""
        return AdventureReference(productID: "", title: title, summary: "")
    }

    /// A character plays an adventure once for credit, so a single play is meant whatever its date. Of several, as with
    /// a Replay, the nearest is, unless two are equally near.
    private func nearest(of plays: [Known], to day: CalendarDay?) throws(Stop) -> Known {
        guard plays.count > 1, let first = plays.first else { return plays[0] }
        let several = Stop.waits(.severalSessions(keys: plays.map(\.key)))
        guard let date = day.flatMap({ SheetDay.date(of: $0.text) }) else { throw several }
        let distances = plays.map { play in
            play.progress.date.day.map { abs($0.timeIntervalSince(date) / 86_400).rounded() } ?? .infinity
        }
        let least = distances.min() ?? .infinity
        guard distances.count(where: { $0 == least }) == 1 else { throw several }
        return zip(plays, distances).first { $0.1 == least }?.0 ?? first
    }

    /// A session paizo.com doesn't list yet, which becomes the real one when it is reported (R1.15).
    private func newSession(for line: Line, code: String) throws(Stop) -> SessionChange {
        guard !code.isEmpty else { throw .waits(.needsAdventure(text: line.row.shownText)) }
        guard code.wholeMatch(of: /0+-\d+/) == nil else { throw .refused(.noAdventure) }
        guard let day = line.row.date.value else {
            throw .waits(.missing(heading: SessionsFile.Heading.date.rawValue))
        }
        var reading = SheetReading(source: .recognized)
        reading.code = code
        reading.playedOn = day.text
        reading.addedAt = now
        let session = UnreportedSheet.session(id: line.ownID, reading: reading, for: character.summary)
        return SessionChange(session: session, reading: reading)
    }
}

extension SessionsFile.Row {
    /// The adventure as the file has it.
    var shownText: String {
        let code = switch scenario {
        case .value(let code): AdventureCode.title(forCode: code)
        case .unreadable(let text), .ambiguous(let text): text
        case .missing, .empty: ""
        }
        return [code, title.value ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
