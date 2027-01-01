/// The numbers of a character's Chronicles (#308): which the app counts, and how the ones somebody knows settle the
/// order of one day's sessions. It works on positions and numbers alone and knows nothing of sessions.
public enum ChronicleNumbers {
    /// The numbers a Chronicle can have.
    public static let allowed = 1...999

    /// What is known of one Chronicle's number.
    public enum Entry: Hashable, Sendable {
        /// The player typed it, or it was read from the sheet.
        case known(Int)
        /// A Chronicle nobody gave a number.
        case open
        /// No Chronicle was earned, as for a repeat without a Replay.
        case noChronicle

        /// A known number stands even for a Chronicle that doesn't count: the player has the paper.
        public init(_ known: Int?, isEarned: Bool) {
            self = known.map { .known($0) } ?? (isEarned ? .open : .noChronicle)
        }
    }

    /// The number of each entry, oldest first; nil where no Chronicle was earned. A known number stays. The others
    /// count on from the highest number so far and leave out every known one, so no counted number is there twice.
    public static func counting(_ entries: [Entry]) -> [Int?] {
        let taken = Set(entries.compactMap(\.known))
        var last = 0
        return entries.map { entry in
            switch entry {
            case .noChronicle: return nil
            case .known(let number):
                last = max(last, number)
                return number
            case .open:
                repeat { last += 1 } while taken.contains(last)
                return last
            }
        }
    }

    /// A session in its settled place.
    public struct Settled<Session> {
        public let session: Session
        /// The number of the Chronicle before it, where that one only comes first because of the numbers; nil where
        /// the order would be the same without them.
        public let movedAfter: Int?
    }

    /// The sessions, oldest first, with each day's numbered ones in the order of their numbers. They only change
    /// places among themselves: one without a number stays where it is, equal numbers keep the order they came in,
    /// and nothing leaves its day.
    ///
    /// This isn't part of comparing two sessions. With numbers on only some of them, such a comparison can go in a
    /// circle (by number C before A, by level A before B and B before C), and a sort then gives any order.
    public static func settling<Session, Day: Equatable>(
        _ sessions: [Session], day: (Session) -> Day, number: (Session) -> Int?
    ) -> [Settled<Session>] {
        var settled = sessions.map { Settled(session: $0, movedAfter: nil) }
        var start = sessions.startIndex
        while start < sessions.endIndex {
            let end = sessions[start...].firstIndex { day($0) != day(sessions[start]) } ?? sessions.endIndex
            let numbered = (start..<end).compactMap { place in
                number(sessions[place]).map { Numbered(place: place, number: $0) }
            }
            var before: Numbered?
            for (target, source) in zip(numbered, numbered.sorted { $0.comesBefore($1) }) {
                let isMoved = before.map { $0.place > source.place } ?? false
                settled[target.place] = Settled(
                    session: sessions[source.place], movedAfter: isMoved ? before?.number : nil)
                before = source
            }
            start = end
        }
        return settled
    }
}

/// Where a numbered session stood before, and its number.
private struct Numbered {
    let place: Int
    let number: Int

    func comesBefore(_ other: Numbered) -> Bool {
        (number, place) < (other.number, other.place)
    }
}

private extension ChronicleNumbers.Entry {
    var known: Int? {
        if case .known(let number) = self { number } else { nil }
    }
}
