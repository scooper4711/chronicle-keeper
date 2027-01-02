import ChronicleKeeperKit
import RecordFiles

/// What an import would do, before anything is written.
public struct ImportPreview: Hashable, Sendable {
    /// Set when there is too much to read; everything else is empty then.
    public internal(set) var refusal: ImportLimits.Refusal?
    /// In the order the player chose them.
    public internal(set) var files: [FileReport] = []
    /// Every line with something in it, file by file.
    public internal(set) var lines: [LineReport] = []
    /// The counted Chronicle numbers to confirm, one entry for each character.
    public internal(set) var numbers: [CountedNumbers] = []
    /// The exact values to write, by character. Characters nothing changes for aren't in it.
    public internal(set) var changes: [CharacterChange] = []

    /// The lines that wait for an answer or a change in the file.
    public var waiting: [LineReport] {
        lines.filter { if case .waits = $0.outcome { true } else { false } }
    }

    public func count(of outcome: LineOutcome) -> Int { lines.count { $0.outcome == outcome } }
    public func count(of note: LineNote) -> Int { lines.count { $0.notes.contains(note) } }
}

public struct FileReport: Hashable, Codable, Sendable {
    public enum State: Hashable, Codable, Sendable {
        case read(FileKind)
        /// The same bytes as an earlier file, so it is read once.
        case sameAs(name: String)
        /// The headings fit none of the kinds, or these.
        case unclear(fits: [FileKind])
        /// Only a restore takes it in.
        case notImported(FileKind)
        case lacksColumn(String)
        case headingTwice(String)
        /// The player saves it again as "CSV UTF-8".
        case notUnicode
        case openQuote(line: Int)
        case empty
    }

    public let id: String
    public let name: String
    public internal(set) var state: State
    /// Headings the app doesn't know, whose columns are left out.
    public internal(set) var unknownHeadings: [String] = []
    /// What only the player can settle, once for the whole file.
    public internal(set) var questions: [FileAnswers.Question] = []
}

public struct LineReport: Hashable, Codable, Sendable {
    public let file: String
    public let line: Int
    /// The item or the adventure, as the file has it.
    public let text: String
    /// The character's number, once it is known.
    public internal(set) var character: String?
    public internal(set) var outcome: LineOutcome
    public internal(set) var notes: [LineNote] = []
    public internal(set) var boughtAfter: Landing?
    public internal(set) var soldAfter: Landing?
}

/// Where a purchase or a sale lands, for the preview to say it in words: "after #2-13: …", or "after the last adventure
/// up to February 13" where a spreadsheet made a date of 2-13.
public struct Landing: Hashable, Codable, Sendable {
    /// The session's key; empty for the starting gold.
    public let key: String
    /// The adventure's title; empty for the starting gold.
    public let title: String
    /// The day it was played, "2026-12-31".
    public let day: String?
    /// The day in the file, when it gave one and no adventure.
    public internal(set) var upTo: String?
}

public enum LineOutcome: Hashable, Codable, Sendable {
    case adds
    /// Values that were empty in the app, by heading.
    case fills([String])
    /// Nothing in it is new.
    case isThere
    /// The player left it out.
    case leftOut
    case waits(WaitReason)
    /// No answer lets it in.
    case refused(LineRefusal)
}

public enum WaitReason: Hashable, Codable, Sendable {
    case unreadable(heading: String, text: String)
    case settledByFile(heading: String, text: String)
    case missing(heading: String)
    case unknownCharacter(text: String)
    case severalCharacters(text: String)
    /// A line without an adventure's number that is none of the character's sessions.
    case needsAdventure(text: String)
    /// The character played it more than once, and the date doesn't say which one is meant.
    case severalSessions(keys: [String])
    /// More than one line is for this adventure.
    case severalLines(title: String)
    /// This column and its ID name different sessions.
    case differsFromID(heading: String)
    case sameNumberTwice(number: Int)
    /// More than one line has the ID of this purchase, as when a row was copied to add another one.
    case samePurchaseTwice(name: String)
    /// Another session of the character has this number.
    case numberTaken(number: Int, key: String)
    case needsPrice
    /// The list's price is for this many, and the line doesn't say whether it means so many.
    case priceIsForSeveral(count: Int)
    case notPlayed(adventure: String)
    case noSuchChronicle(number: Int, last: Int)
    case severalChronicles(number: Int)
    case soldBeforeBought
    /// A repeat without a Replay, where nothing can be bought or sold.
    case doesNotCount(title: String)
    /// Only an ID says where it belongs, and the app doesn't know it.
    case placeUnknown(heading: String)
    /// It uses a counted Chronicle number that the player hasn't confirmed.
    case countedNumber
    /// The character has this item for this price, bought after another adventure.
    case atAnotherPlace(Landing)
}

public enum LineRefusal: Hashable, Codable, Sendable {
    case anotherPlayer(number: String)
    /// Season 0: how a character was made, which is no adventure.
    case noAdventure
    /// The app keeps no ledger for the character's campaign.
    case noLedger
    case tooManyForCharacter(limit: Int)
}

/// What the player should know of a line that goes in.
public enum LineNote: Hashable, Codable, Sendable {
    /// The app doesn't know this ID for the character, so it counts as none.
    case unknownID(heading: String)
    case listPrice
    case notInList
    case noLevelOrRarity
    /// The app has another value, which stays.
    case keeps(heading: String)
    /// This value isn't taken.
    case notTaken(heading: String, text: String)
    /// It came in with an earlier import of this file, and the player changed it since.
    case changedSince
}

/// The Chronicle numbers in the files that the app only counted, for the player to compare with their papers.
public struct CountedNumbers: Hashable, Codable, Sendable {
    public struct Number: Hashable, Codable, Sendable {
        public let number: Int
        public let session: Landing
    }

    public let character: String
    public let numbers: [Number]
    /// How many lines wait for it.
    public let lines: Int

    /// With the ones of a later file for the same character.
    func followed(by later: CountedNumbers) -> CountedNumbers {
        let more = later.numbers.filter { !numbers.contains($0) }
        return CountedNumbers(
            character: character, numbers: (numbers + more).sorted { $0.number < $1.number },
            lines: lines + later.lines)
    }
}
