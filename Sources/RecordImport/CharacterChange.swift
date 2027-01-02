import ChronicleKeeperKit
import Foundation

/// The exact values an import writes for one character. `apply` is the only way in, for the preview's own reckoning as
/// well as for writing.
public struct CharacterChange: Hashable, Sendable {
    /// The character's number, as the app has it.
    public let character: String
    public internal(set) var sessions: [SessionChange] = []
    /// The purchases that are new.
    public internal(set) var added: [Purchase] = []
    /// Purchases the app has, whole, with what was empty filled in.
    public internal(set) var filled: [Purchase] = []

    var isEmpty: Bool { sessions.isEmpty && added.isEmpty && filled.isEmpty }

    /// With what a later file brings for the same character.
    func followed(by later: CharacterChange) -> CharacterChange {
        var change = self
        change.sessions += later.sessions
        change.added += later.added
        for purchase in later.filled {
            if let index = change.added.firstIndex(where: { $0.id == purchase.id }) {
                change.added[index] = purchase
            } else {
                change.filled.append(purchase)
            }
        }
        return change
    }

    public func apply(to settings: inout CharacterSettings) {
        for session in sessions { session.apply(to: &settings) }
        for purchase in added + filled { settings.wealth.add(purchase) }
    }
}

/// What one session gets. Nil leaves what the app has.
public struct SessionChange: Hashable, Sendable {
    public let session: PlayedSession
    /// For a session paizo.com doesn't list yet: what makes the app show it.
    public internal(set) var reading: SheetReading?
    public internal(set) var earned: Int?
    public internal(set) var earnedIncome: Int?
    public internal(set) var chronicleNumber: Int?
    public internal(set) var replay: Bool?
    public internal(set) var pregenLevel: Int?
    public internal(set) var creditTiming: String?
    /// The whole correction, with the part the player had already.
    public internal(set) var correction: SessionOverride?

    init(session: PlayedSession, reading: SheetReading? = nil) {
        self.session = session
        self.reading = reading
    }

    var isEmpty: Bool { self == SessionChange(session: session) }

    func apply(to settings: inout CharacterSettings) {
        let key = session.keyWithinCharacter
        if let reading { settings.wealth.sheetReadings[key] = reading }
        if let earned { settings.wealth.earned[key] = earned }
        if let earnedIncome { settings.wealth.earnedIncome[key] = earnedIncome }
        if let chronicleNumber { settings.wealth.chronicleNumbers[key] = chronicleNumber }
        if let replay { settings.wealth.replays[key] = replay }
        if let pregenLevel { settings.wealth.pregenLevels[key] = pregenLevel }
        if let creditTiming { settings.wealth.creditTimings[key] = creditTiming }
        if let correction { settings.setOverride(correction, for: session) }
    }
}
