import ChronicleKeeperKit
import RecordFiles

/// Finds the session that a file's Bought After or Sold After means for one character.
struct PlaceFinder {
    /// One of the two columns of a line, with its ID and what the player answered.
    struct Question {
        let heading: PurchasesFile.Heading
        let cell: Cell<LedgerPlace>
        let id: Cell<String>
        let answer: String?
        /// For a sale: where the purchase is, which it can't come before.
        var notBefore: String?
    }

    /// A place, and the number it was found by when the app only counted that.
    struct Found {
        var landing: Landing
        var countedNumber: Int?
    }

    let order: LedgerOrder
    /// Oldest first.
    private let plays: [SessionProgress]
    private let byKey: [String: SessionProgress]
    private static let start = Landing(key: "", title: "", day: nil)

    init(_ character: CharacterRecord) {
        order = WealthLedger(record: character).order
        plays = character.sessions.reversed()
        byKey = Dictionary(plays.map { ($0.session.keyWithinCharacter, $0) }) { first, _ in first }
    }

    func landing(_ key: String) -> Landing {
        guard let play = byKey[key] else { return Self.start }
        return Landing(key: key, title: play.session.adventure.shownTitle, day: play.date.day.map(PaizoDay.text))
    }

    func landing(ofCounted number: Int) -> Landing? {
        plays.first { $0.chronicleNumber == number }.map { landing($0.session.keyWithinCharacter) }
    }

    func isListed(_ key: String) -> Bool { order.contains(key) }

    func place(_ asked: Question) throws(Stop) -> Found {
        let found = try unchecked(asked)
        let key = found.landing.key
        guard !order.isLocked(key) else { throw .waits(.doesNotCount(title: found.landing.title)) }
        guard order.position(of: key) >= asked.notBefore.map(order.position) ?? 0 else {
            throw .waits(.soldBeforeBought)
        }
        return found
    }

    private func unchecked(_ asked: Question) throws(Stop) -> Found {
        if let key = asked.answer, isListed(key) { return Found(landing: landing(key)) }
        if let trouble = asked.cell.trouble(under: asked.heading, asking: .dayOrder) { throw Stop(trouble) }
        guard let id = asked.id.value else { return try found(asked) }
        let key = LedgerPlace.key(ofID: id)
        guard isListed(key) else {
            // Without the readable column, "empty" would quietly mean the starting gold.
            guard asked.cell.value != nil else { throw .waits(.placeUnknown(heading: asked.heading.rawValue)) }
            return try found(asked)
        }
        guard agrees(asked, with: key) else { throw .waits(.differsFromID(heading: asked.heading.rawValue)) }
        return Found(landing: landing(key))
    }

    /// Two adventures of one day are both "that day", and an empty cell says nothing against the ID.
    private func agrees(_ asked: Question, with key: String) -> Bool {
        guard let place = asked.cell.value else { return true }
        if case .day(let day) = place, landing(key).day == day.text { return true }
        return (try? found(asked))?.landing.key == key
    }

    private func found(_ asked: Question) throws(Stop) -> Found {
        switch asked.cell.value {
        case nil, .start: return Found(landing: Self.start)
        case .chronicle(let number): return try chronicle(number)
        case .adventure(let code): return Found(landing: try adventure(code, notBefore: asked.notBefore))
        case .day(let day):
            // ISO days sort as text. A session without a day stands before all others (`ProgressCalculator.history`).
            let last = plays.last { play in
                !isLocked(play) && play.date.day.map(PaizoDay.text) ?? "" <= day.text
            }
            var landing = last.map { landing($0.session.keyWithinCharacter) } ?? Self.start
            landing.upTo = day.text
            return Found(landing: landing)
        }
    }

    private func chronicle(_ number: Int) throws(Stop) -> Found {
        let fits = plays.filter { $0.chronicleNumber == number }
        guard let play = fits.first else {
            throw .waits(.noSuchChronicle(number: number, last: plays.compactMap(\.chronicleNumber).max() ?? 0))
        }
        guard fits.count == 1 else { throw .waits(.severalChronicles(number: number)) }
        return Found(
            landing: landing(play.session.keyWithinCharacter), countedNumber: play.knownNumber == nil ? number : nil)
    }

    /// The first play; for a sale, the first that isn't before the purchase.
    private func adventure(_ code: String, notBefore key: String?) throws(Stop) -> Landing {
        let all = plays.filter { AdventureClassifier.code(of: $0.session.adventure) == code }
        guard let first = all.first else { throw .waits(.notPlayed(adventure: code)) }
        let earliest = key.map(order.position) ?? 0
        let fits = all.first { !isLocked($0) && order.position(of: $0.session.keyWithinCharacter) >= earliest }
        return landing((fits ?? first).session.keyWithinCharacter)
    }

    private func isLocked(_ play: SessionProgress) -> Bool { order.isLocked(play.session.keyWithinCharacter) }
}
