import ChronicleKeeperKit
import Foundation
import PublishedAdventures
import RecordFiles

/// Works out what the lines of one sessions.csv change.
struct SessionImport {
    typealias Line = SessionFinder.Line

    private(set) var reports: [LineReport] = []
    private(set) var changes: [CharacterChange] = []
    private let table: LevelTable
    private let eventDates: EventDates

    init(_ lines: [Line], into record: ImportRecord, now: Date) {
        let roster = record.roster
        table = record.table
        eventDates = roster.eventDates
        let sorted = CharacterSorter(roster.characters).sort(lines) { ($0.character, $0.shownText) }
        reports = sorted.stopped
        for (character, lines) in sorted.byCharacter { add(lines, of: character, now: now) }
    }

    private mutating func add(_ lines: [Line], of character: CharacterRecord, now: Date) {
        let finder = SessionFinder(character, now: now)
        var found: [(line: Line, change: SessionChange)] = []
        for line in lines {
            do throws(Stop) {
                if let trouble = line.row.troubles.first { throw Stop(trouble) }
                found.append((line, try finder.change(for: line)))
            } catch {
                report(line, of: character, as: error.outcome)
            }
        }
        let conflicts = SessionConflicts(found, in: character)
        var change = CharacterChange(character: character.id)
        var count = character.sessions.count
        for (line, session) in found {
            do throws(Stop) {
                try conflicts.check(line, session)
                if session.reading != nil {
                    guard count < ImportLimits.perCharacter else {
                        throw .refused(.tooManyForCharacter(limit: ImportLimits.perCharacter))
                    }
                    count += 1
                }
                let filled = try filled(session, from: line, of: character)
                if !filled.isEmpty { change.sessions.append(filled) }
            } catch {
                report(line, of: character, as: error.outcome)
            }
        }
        if !change.isEmpty { changes.append(change) }
    }

    private mutating func filled(
        _ change: SessionChange, from line: Line, of character: CharacterRecord
    ) throws(Stop) -> SessionChange {
        let calculator = ProgressCalculator(campaign: character.campaign, eventDates: eventDates, table: table)
        var filler = SessionFiller(change, settings: character.settings, calculator: calculator)
        try filler.fill(from: line.row, in: character.campaign)
        let outcome: LineOutcome = change.reading != nil ? .adds
            : filler.filled.isEmpty ? .isThere : .fills(filler.filled)
        report(line, of: character, as: outcome, notes: filler.notes)
        return filler.change
    }

    private mutating func report(
        _ line: Line, of character: CharacterRecord, as outcome: LineOutcome, notes: [LineNote] = []
    ) {
        var report = line.report(line.row.shownText, outcome: outcome)
        report.character = character.id
        report.notes = notes
        reports.append(report)
    }
}

/// What two lines of one character can't both have: a session, an adventure played once, or a Chronicle's number.
private struct SessionConflicts {
    private let linesBySession: [String: Int]
    private let newByAdventure: [String: Int]
    private let linesByNumber: [Int: Int]
    private let numbers: [String: Int]
    private let sessionByNumber: [Int: String]

    init(_ found: [(line: SessionFinder.Line, change: SessionChange)], in character: CharacterRecord) {
        let numbers = character.settings.wealth.chronicleNumbers
        self.numbers = numbers
        let listed = Set(character.sessions.map(\.session.keyWithinCharacter))
        sessionByNumber = Dictionary(
            numbers.filter { listed.contains($0.key) }.map { ($0.value, $0.key) }) { min($0, $1) }
        linesBySession = Self.counts(found.filter { $0.change.reading == nil }.map(\.change.key))
        newByAdventure = Self.counts(found.filter { !$0.line.answer.isAnother }.compactMap(\.change.reading?.code))
        linesByNumber = Self.counts(found.filter { numbers[$0.change.key] == nil }
            .compactMap(\.line.row.knownChronicle.value))
    }

    func check(_ line: SessionFinder.Line, _ change: SessionChange) throws(Stop) {
        let sameAdventure = line.answer.isAnother ? 0 : change.reading?.code.flatMap { newByAdventure[$0] } ?? 0
        if max(sameAdventure, change.reading == nil ? linesBySession[change.key] ?? 0 : 0) > 1 {
            throw .waits(.severalLines(title: change.session.adventure.shownTitle))
        }
        // A number the player typed in the app stays, whatever the line says.
        guard let number = line.row.knownChronicle.value, numbers[change.key] == nil else { return }
        if linesByNumber[number] ?? 0 > 1 { throw .waits(.sameNumberTwice(number: number)) }
        if let key = sessionByNumber[number] { throw .waits(.numberTaken(number: number, key: key)) }
    }

    private static func counts<Value: Hashable>(_ values: [Value]) -> [Value: Int] {
        Dictionary(values.map { ($0, 1) }, uniquingKeysWith: +)
    }
}

private extension SessionChange {
    var key: String { session.keyWithinCharacter }
}
