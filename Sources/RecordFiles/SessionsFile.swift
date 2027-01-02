import ChronicleKeeperKit
import ChronicleNumbers
import Foundation

/// sessions.csv: what the player added to each adventure, such as its gold.
public enum SessionsFile {
    public static let name = "sessions.csv"

    public enum Heading: String, CaseIterable {
        case character = "Character", date = "Date", scenario = "Scenario", title = "Title", gold = "Gold"
        case earnedIncome = "Earned Income", chronicle = "Chronicle", chronicleFrom = "Chronicle From"
        case gameMaster = "GM", xp = "XP", track = "Track", replay = "Replay", pregenLevel = "Pregen Level"
        case creditApplied = "Credit Applied", sessionID = "Session ID"
    }

    public static var headings: [String] { Heading.allCases.map(\.rawValue) }

    /// How the app came by a Chronicle's number. One it only counted is never taken for a known one: it moves on
    /// when an older session turns up.
    public enum NumberOrigin: String, CaseIterable, Hashable, Sendable {
        case typed, sheet, counted
    }

    public struct Row: Hashable, Sendable {
        public let number: Int
        public let character: Cell<String>
        public let date: Cell<CalendarDay>
        /// The adventure's code, as `AdventureClassifier` gives it.
        public let scenario: Cell<String>
        public let title: Cell<String>
        public let gold: Cell<Amount>
        public let earnedIncome: Cell<Amount>
        public let chronicle: Cell<Int>
        public let chronicleFrom: Cell<NumberOrigin>
        public let gameMaster: Cell<String>
        /// The XP and the track only where the player corrected what the app works out.
        public let xp: Cell<Decimal>
        public let track: Cell<Track>
        public let replay: Cell<Bool>
        public let pregenLevel: Cell<Int>
        /// A `CreditTiming`'s raw value, or a word a newer version wrote, kept as it is.
        public let creditApplied: Cell<String>
        public let sessionID: Cell<String>
    }

    public static func data(of characters: [CharacterRecord]) -> Data {
        CSVText.data(of: [headings] + characters.flatMap(rows))
    }

    public static func rows(in table: CSVTable, answers: FileAnswers = FileAnswers()) -> [Row] {
        let numbers: [Heading] = [.gold, .earnedIncome, .chronicle, .xp, .pregenLevel]
        let parser = CellParser(
            table: table, numbers: numbers.map(\.rawValue), days: [Heading.date.rawValue], answers: answers)
        return table.lines.map { Row(line: $0, parser: parser) }
    }

    /// Every session of the character, oldest first, then what was added to sessions paizo.com no longer lists.
    private static func rows(of character: CharacterRecord) -> [[String]] {
        let listed = character.sessions.reversed().map { progress in
            described(progress).merging(added(
                to: progress.session.keyWithinCharacter, override: character.settings.override(for: progress.session),
                in: character)) { described, _ in described }
        }
        let keys = Set(character.sessions.map(\.session.keyWithinCharacter))
        let unlisted = character.settings.sessionKeys.subtracting(keys).sorted()
            .filter { key in !keys.contains { key.hasPrefix($0 + "#") } }
            .map { added(to: $0, override: character.settings.overrides[$0], in: character) }
        return (listed + unlisted).map { cells in Heading.allCases.map { cells[$0] ?? "" } }
    }

    private static func described(_ progress: SessionProgress) -> [Heading: String] {
        let session = progress.session
        return [
            .date: progress.date.day.map(PaizoDay.text) ?? "",
            .scenario: AdventureClassifier.code(of: session.adventure).map(ScenarioText.text) ?? "",
            .title: session.adventure.shownTitle,
            .gameMaster: session.gameMaster,
            .chronicle: progress.chronicleNumber.map(String.init) ?? "",
            .chronicleFrom: progress.chronicleNumber == nil ? ""
                : (progress.knownNumber == nil ? NumberOrigin.counted : .typed).rawValue
        ]
    }

    private static func added(
        to key: String, override: SessionOverride?, in character: CharacterRecord
    ) -> [Heading: String] {
        let wealth = character.settings.wealth
        let amount = { (copper: Int) in Amount(copper: copper, in: character.currency).description }
        return [
            .character: character.id, .gold: wealth.earned[key].map(amount) ?? "",
            .earnedIncome: wealth.earnedIncome[key].map(amount) ?? "",
            .chronicle: wealth.chronicleNumbers[key].map(String.init) ?? "",
            .chronicleFrom: wealth.chronicleNumbers[key] == nil ? "" : NumberOrigin.typed.rawValue,
            .xp: override?.xp.map(DecimalText.text) ?? "", .track: override?.track?.displayName ?? "",
            .replay: wealth.replays[key].map { $0 ? "Yes" : "No" } ?? "",
            .pregenLevel: wealth.pregenLevels[key].map(String.init) ?? "",
            .creditApplied: wealth.creditTimings[key] ?? "", .sessionID: key
        ]
    }
}

extension SessionsFile.Row {
    fileprivate init(line: CSVTable.Line, parser: CellParser) {
        func text(_ heading: SessionsFile.Heading) -> Cell<String> { parser.text(heading.rawValue, in: line) }
        number = line.number
        character = text(.character)
        date = parser.day(SessionsFile.Heading.date.rawValue, in: line)
        scenario = text(.scenario).map(ScenarioText.code)
        title = text(.title)
        gold = parser.amount(SessionsFile.Heading.gold.rawValue, in: line)
        earnedIncome = parser.amount(SessionsFile.Heading.earnedIncome.rawValue, in: line)
        chronicle = parser.whole(
            SessionsFile.Heading.chronicle.rawValue, in: line, within: ChronicleNumbers.allowed)
        chronicleFrom = parser.word(
            SessionsFile.Heading.chronicleFrom.rawValue, in: line)
        gameMaster = text(.gameMaster)
        xp = parser.number(SessionsFile.Heading.xp.rawValue, in: line, within: Limits.xp)
        track = parser.word(SessionsFile.Heading.track.rawValue, in: line)
        replay = parser.yesOrNo(SessionsFile.Heading.replay.rawValue, in: line)
        pregenLevel = parser.whole(
            SessionsFile.Heading.pregenLevel.rawValue, in: line, within: Limits.characterLevel)
        creditApplied = text(.creditApplied)
        sessionID = text(.sessionID)
    }

    /// The Chronicle's number when somebody knows it. A file without a word on where it came from was made by hand,
    /// so its number was typed; with a word this version doesn't know, the number isn't taken.
    public var knownChronicle: Cell<Int> {
        switch chronicleFrom {
        case .missing, .empty, .value(.typed), .value(.sheet): chronicle
        case .value(.counted): .empty
        case .ambiguous(let text), .unreadable(let text): .unreadable(text)
        }
    }

    /// The cells that can't be taken as they are. Two aren't among them: an unknown word in Chronicle From only keeps
    /// the number out, and an adventure without a number may still be found by its title.
    public var troubles: [CellTrouble] {
        typealias Heading = SessionsFile.Heading
        return [
            date.trouble(under: Heading.date, asking: .dayOrder),
            gold.trouble(under: Heading.gold, asking: .decimalMark),
            earnedIncome.trouble(under: Heading.earnedIncome, asking: .decimalMark),
            chronicle.trouble(under: Heading.chronicle, asking: .decimalMark),
            xp.trouble(under: Heading.xp, asking: .decimalMark), track.trouble(under: Heading.track),
            replay.trouble(under: Heading.replay),
            pregenLevel.trouble(under: Heading.pregenLevel, asking: .decimalMark)
        ].compactMap { $0 }
    }

    /// Settles what the player added to a session whose ID the app knows: what the backup says wins, empty or not.
    public func restore(
        to settings: inout CharacterSettings, key: String, session: PlayedSession?, in currency: Currency
    ) {
        gold.map { $0.copper(in: currency) }.settle { settings.wealth.earned[key] = $0 }
        earnedIncome.map { $0.copper(in: currency) }.settle { settings.wealth.earnedIncome[key] = $0 }
        knownChronicle.settle { settings.wealth.chronicleNumbers[key] = $0 }
        replay.settle { settings.wealth.replays[key] = $0 }
        pregenLevel.settle { settings.wealth.pregenLevels[key] = $0 }
        creditApplied.settle { settings.wealth.creditTimings[key] = $0 }
        var override = session.flatMap(settings.override) ?? settings.overrides[key] ?? SessionOverride()
        xp.settle { override.xp = $0.map(DecimalText.double) }
        track.settle { override.track = $0 }
        let kept = override == SessionOverride() ? nil : override
        if let session { settings.setOverride(kept, for: session) } else { settings.overrides[key] = kept }
    }
}

extension CharacterSettings {
    /// The keys of every session the player added something to.
    fileprivate var sessionKeys: Set<String> {
        // A correction is filed under the session's key and once more under its ID, which goes on with the name.
        let corrected = overrides.keys.filter { key in !overrides.keys.contains { key.hasPrefix($0 + "#") } }
        return Set(corrected).union(wealth.earned.keys).union(wealth.earnedIncome.keys)
            .union(wealth.chronicleNumbers.keys).union(wealth.replays.keys).union(wealth.pregenLevels.keys)
            .union(wealth.creditTimings.keys)
    }
}
