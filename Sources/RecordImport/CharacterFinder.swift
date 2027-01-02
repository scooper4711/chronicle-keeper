import ChronicleKeeperKit
import RecordFiles

/// Ends the work on a line with what the preview says of it.
struct Stop: Error {
    let outcome: LineOutcome

    static func waits(_ reason: WaitReason) -> Stop { Stop(outcome: .waits(reason)) }
    static func refused(_ reason: LineRefusal) -> Stop { Stop(outcome: .refused(reason)) }

    init(outcome: LineOutcome) {
        self.outcome = outcome
    }

    init(_ trouble: CellTrouble) {
        outcome = .waits(
            trouble.question == nil ? .unreadable(heading: trouble.heading, text: trouble.text)
                : .settledByFile(heading: trouble.heading, text: trouble.text))
    }
}

/// Finds the character a line names. What the file says never becomes a character's number itself: the number is always
/// one the app has.
struct CharacterFinder {
    private let byNumber: [String: CharacterRecord]
    private let byShortNumber: [Substring: [CharacterRecord]]
    private let byName: [String: [CharacterRecord]]
    private let players: Set<Substring>

    init(_ characters: [CharacterRecord]) {
        byNumber = Dictionary(characters.map { ($0.id, $0) }) { first, _ in first }
        byShortNumber = Dictionary(grouping: characters) { $0.id.split(separator: "-").last ?? "" }
        byName = Dictionary(grouping: characters) { PlainText.of($0.name) }
        players = Set(characters.compactMap { $0.id.split(separator: "-").first })
    }

    /// The full number, "2001" or a name that only one character has. `chosen` are the player's answers by text.
    func character(_ cell: Cell<String>, chosen: [String: String]) throws(Stop) -> CharacterRecord {
        guard let text = cell.value else { throw .waits(.missing(heading: PurchasesFile.Heading.character.rawValue)) }
        let number = text.replacing(/[–—−]/, with: "-")
        if let character = byNumber[number] { return character }
        if let match = number.wholeMatch(of: /(\d+)-\d+/), !players.contains(match.1) {
            throw .refused(.anotherPlayer(number: number))
        }
        if let character = chosen[text].flatMap({ byNumber[$0] }) { return character }
        let fits = byShortNumber[number[...]] ?? byName[PlainText.of(text)] ?? []
        guard let only = fits.first else { throw .waits(.unknownCharacter(text: text)) }
        guard fits.count == 1 else { throw .waits(.severalCharacters(text: text)) }
        return only
    }
}
