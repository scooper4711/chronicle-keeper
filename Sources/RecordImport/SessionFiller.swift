import ChronicleKeeperKit
import Foundation
import RecordFiles

/// Fills what is empty for one session from its line. What the player has stays.
struct SessionFiller {
    private typealias Heading = SessionsFile.Heading

    private let settings: CharacterSettings
    private let calculator: ProgressCalculator
    private(set) var change: SessionChange
    /// The headings of what was filled.
    private(set) var filled: [String] = []
    private(set) var notes: [LineNote] = []

    private var key: String { change.session.keyWithinCharacter }

    init(_ change: SessionChange, settings: CharacterSettings, calculator: ProgressCalculator) {
        self.change = change
        self.settings = settings
        self.calculator = calculator
    }

    mutating func fill(from row: SessionsFile.Row, in campaign: Campaign) throws(Stop) {
        try fillMoney(from: row, in: campaign)
        change.chronicleNumber = new(
            row.knownChronicle.value, over: settings.wealth.chronicleNumbers[key], under: .chronicle)
        if let word = row.chronicleFrom.trouble(under: Heading.chronicleFrom) {
            notes.append(.notTaken(heading: word.heading, text: word.text))
        }
        // A "No" says nothing that isn't so already.
        change.replay = new(row.replay.value == true ? true : nil, over: settings.wealth.replays[key], under: .replay)
        change.pregenLevel = new(row.pregenLevel.value, over: settings.wealth.pregenLevels[key], under: .pregenLevel)
        fillTiming(row.creditApplied.value)
        fillCorrection(track: row.track.value, xp: row.xp.value.map { NSDecimalNumber(decimal: $0).doubleValue })
        if change.reading != nil, let name = row.gameMaster.value {
            notes.append(.notTaken(heading: Heading.gameMaster.rawValue, text: name))
        }
        if let id = row.sessionID.value, id != key { notes.append(.unknownID(heading: Heading.sessionID.rawValue)) }
    }

    private mutating func fillMoney(from row: SessionsFile.Row, in campaign: Campaign) throws(Stop) {
        // Gold of a campaign without a ledger would never be seen.
        guard ItemGame(campaign: campaign) != nil else {
            for (cell, heading) in [(row.gold, Heading.gold), (row.earnedIncome, .earnedIncome)] {
                guard let amount = cell.value else { continue }
                notes.append(.notTaken(heading: heading.rawValue, text: amount.description))
            }
            return
        }
        let currency = CampaignRules(campaign: campaign).currency
        let earned = try row.gold.copper(in: currency, under: Heading.gold)
        let income = try row.earnedIncome.copper(in: currency, under: Heading.earnedIncome)
        change.earned = new(earned, over: settings.wealth.earned[key], under: .gold)
        change.earnedIncome = new(income, over: settings.wealth.earnedIncome[key], under: .earnedIncome)
    }

    private mutating func fillTiming(_ word: String?) {
        guard let word else { return }
        if CreditTiming(rawValue: word) != nil {
            change.creditTiming = new(word, over: settings.wealth.creditTimings[key], under: .creditApplied)
        } else {
            notes.append(.notTaken(heading: Heading.creditApplied.rawValue, text: word))
        }
    }

    /// XP and track are kept only where they differ from what the app works out, with the line's other values in.
    private mutating func fillCorrection(track: Track?, xp: Double?) {
        var settings = settings
        change.apply(to: &settings)
        let existing = settings.override(for: change.session) ?? SessionOverride()
        var correction = existing
        func worked() -> SessionProgress {
            settings.setOverride(correction == SessionOverride() ? nil : correction, for: change.session)
            return calculator.progress(of: change.session, settings: settings)
        }
        if let track, worked().track != track {
            correction.track = new(track, over: existing.track, under: .track) ?? existing.track
        }
        if let xp, worked().xp != xp {
            correction.xp = new(xp, over: existing.xp, under: .xp) ?? existing.xp
            // A typed XP sets the sheet aside, and with it the track the sheet gave.
            if let track, existing.track == nil, worked().track != track {
                correction.track = track
                filled.append(Heading.track.rawValue)
            }
        }
        if correction != existing { change.correction = correction }
    }

    /// The file's value where the app has none.
    private mutating func new<Value: Equatable>(
        _ value: Value?, over existing: Value?, under heading: Heading
    ) -> Value? {
        guard let value, value != existing else { return nil }
        guard existing == nil else {
            notes.append(.keeps(heading: heading.rawValue))
            return nil
        }
        filled.append(heading.rawValue)
        return value
    }
}

extension Cell where Value == Amount {
    /// Nil for an empty cell; an amount the currency can't pay, such as half a tenth of a credit, can't be read.
    func copper(in currency: Currency, under heading: some RawRepresentable<String>) throws(Stop) -> Int? {
        guard let amount = value else { return nil }
        guard let copper = amount.copper(in: currency) else {
            throw .waits(.unreadable(heading: heading.rawValue, text: amount.description))
        }
        return copper
    }
}
