import RecordFiles

/// What the player answered to a preview's questions, by file and line. It can be saved: the system may end the app
/// while the player looks something up in the spreadsheet. An answer that no longer fits is asked again.
public struct ImportAnswers: Hashable, Codable, Sendable {
    /// By `ImportFile.id`.
    public var files: [String: ImportFileAnswers]
    /// The counted Chronicle numbers the player said are right: by character, each number with its session's key. When
    /// a number has come to mean another session since, it is asked again.
    public var numbers: [String: [Int: String]]

    public init(files: [String: ImportFileAnswers] = [:], numbers: [String: [Int: String]] = [:]) {
        self.files = files
        self.numbers = numbers
    }
}

public struct ImportFileAnswers: Hashable, Codable, Sendable {
    /// For a file whose headings don't say what it is.
    public var kind: FileKind?
    public var reading: FileAnswers
    /// The character's number for a text in the Character column that fits none or several.
    public var characters: [String: String]
    /// By the spreadsheet's row number.
    public var lines: [Int: LineAnswer]

    public init(
        kind: FileKind? = nil, reading: FileAnswers = FileAnswers(), characters: [String: String] = [:],
        lines: [Int: LineAnswer] = [:]
    ) {
        self.kind = kind
        self.reading = reading
        self.characters = characters
        self.lines = lines
    }
}

public struct LineAnswer: Hashable, Codable, Sendable {
    public var isLeftOut = false
    /// It's another one, not the one the app has or another line names: a second play, or a second purchase.
    public var isAnother = false
    /// The number of the adventure a session's line means.
    public var adventure: String?
    /// The key of the character's session that a session's line means.
    public var session: String?
    /// The price of one, in copper.
    public var price: Int?
    /// The key of the session it was bought after; empty for the starting gold.
    public var boughtAfter: String?
    public var soldAfter: String?

    public init() {}
}
