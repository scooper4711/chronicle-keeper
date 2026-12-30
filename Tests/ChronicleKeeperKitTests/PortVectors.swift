import Foundation
@testable import ChronicleKeeperDemo
@testable import ChronicleKeeperKit

/// What the app works out for the demo account, in plain JSON, for a port of the app to compute from the same demo
/// data and compare (Chronicle Keeper for Android). Money is in copper, dates are UTC days (`yyyy-MM-dd`), and a
/// field the result doesn't have is left out.
enum PortVectors {
    /// Every demo character's results, by character number.
    static func characters() -> [String: CharacterVector] {
        let roster = demoRoster()
        let eligibility = RewardEligibility(catalog: RewardCatalog(offers: DemoRewards.offers, fetchedAt: .distantPast))
        return Dictionary(uniqueKeysWithValues: roster.characters.map { record in
            let claimable = eligibility.claimable(for: record, owned: roster.boons(for: record.id))
            return (record.id, CharacterVector(record, boons: roster.boons(for: record.id), claimable: claimable))
        })
    }

    /// "Who can play" for three of the demo catalog's adventures: one two characters played, one above every
    /// character's level, and a Starfinder one.
    static func whoCanPlay() -> [WhoCanPlayVector] {
        let roster = demoRoster()
        return ["#6-02: The Lantern Fair", "#6-17: Embers over Brightwater", "#1-03: Static on the Drift"]
            .compactMap { title in DemoAdventureSearch.published.first { $0.title == title } }
            .map { WhoCanPlayVector(AdventureEntry(published: $0), roster: roster) }
    }

    /// The demo account as the app shows it: its sessions, its ledgers and sheets, and its boons.
    static func demoRoster() -> CharacterRoster {
        let account = DemoAccount.snapshot()
        var roster = CharacterRoster(
            summaries: account.characters, sessions: account.sessions, settings: DemoWealth.settings)
        roster.attach(account.boons)
        return roster
    }

    static func day(_ date: SessionDate) -> String? {
        date.day.map { day in
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
    }
}

struct CharacterVector: Encodable, Equatable {
    struct Level: Encodable, Equatable {
        let level: Int
        let xp: Double
        let xpIntoLevel: Double
        let xpPerLevel: Double
    }

    struct Reward: Encodable, Equatable {
        let offers: [String]
        let reason: String
        let sessionIDs: [String]
        let faction: String
    }

    let number: String
    let name: String
    let campaign: String
    let level: Level
    /// Newest first, as the Sessions tab lists them.
    let sessions: [SessionVector]
    let ledger: LedgerVector
    let boons: [String]
    let claimableRewards: [Reward]

    init(_ record: CharacterRecord, boons: [Boon], claimable: [ClaimableReward]) {
        number = record.id
        name = record.name
        campaign = record.campaign.shortName
        level = Level(level: record.level.level, xp: record.level.xp, xpIntoLevel: record.level.xpIntoLevel,
                      xpPerLevel: record.level.xpPerLevel)
        sessions = record.sessions.map(SessionVector.init)
        ledger = LedgerVector(WealthLedger(record: record))
        self.boons = boons.map(\.name)
        claimableRewards = claimable.map {
            Reward(offers: $0.offers.map(\.name), reason: $0.reason, sessionIDs: $0.sessionIDs, faction: $0.faction)
        }
    }
}

struct SessionVector: Encodable, Equatable {
    let id: String
    let key: String
    let adventure: String
    let kind: String
    let isReported: Bool
    let date: String?
    let dateIsInferred: Bool
    let track: String
    let trackSource: String
    let xp: Double
    let xpSource: String
    let xpLost: Double
    let totalXP: Double
    let levelWhenPlayed: Int
    let isOutOfLevelRange: Bool
    let creditLevel: Int
    let creditProgress: Double
    let applyOrder: Int
    /// The session that earned the Chronicle first, for a repeat (R2.12).
    let duplicateOf: String?
    let isReplayed: Bool
    let counts: Bool

    init(_ progress: SessionProgress) {
        id = progress.id
        key = progress.session.keyWithinCharacter
        adventure = progress.session.adventure.title
        kind = progress.kind.rawValue
        isReported = progress.isReported
        date = PortVectors.day(progress.date)
        dateIsInferred = progress.date.isInferred
        track = progress.track.rawValue
        trackSource = progress.trackSource.rawValue
        xp = progress.xp
        xpSource = progress.xpSource.rawValue
        xpLost = progress.xpLost
        totalXP = progress.totalXP
        levelWhenPlayed = progress.levelWhenPlayed
        isOutOfLevelRange = progress.isOutOfLevelRange
        creditLevel = progress.creditLevel
        creditProgress = progress.creditProgress
        applyOrder = progress.applyOrder
        duplicateOf = progress.duplicate?.earlierSessionID
        isReplayed = progress.isReplayed
        counts = progress.counts
    }
}

struct LedgerVector: Encodable, Equatable {
    struct Group: Encodable, Equatable {
        /// The key purchases carry in `boughtAfter`: empty for the starting funds, "unlisted" for purchases whose
        /// adventure paizo.com no longer lists.
        let key: String
        let place: String
        let characterLevel: Int
        let lines: [Line]
    }

    struct Line: Encodable, Equatable {
        let type: String
        /// What the line adds to the balance; negative for a purchase, 0 for gold not counted.
        let amount: Int
        let balance: Int
        /// The gold entered for the adventure, which a line not counted shows; absent when the field is empty.
        let entered: Int?
        let item: String?
        let marks: [Mark]?
    }

    struct Mark: Encodable, Equatable {
        let type: String
        let itemLevel: Int?
        let limit: Int?
        let rarity: String?
    }

    let currency: String
    let balance: Int
    let isOverspent: Bool
    let adventuresWithoutGold: Int
    let groups: [Group]

    init(_ ledger: WealthLedger) {
        currency = ledger.currency == .credits ? "credits" : "gold"
        balance = ledger.balance
        isOverspent = ledger.isOverspent
        adventuresWithoutGold = ledger.adventuresWithoutGold
        groups = ledger.groups.map { group in
            Group(key: group.id, place: Self.place(group.place), characterLevel: group.characterLevel,
                  lines: group.lines.map(Self.line))
        }
    }

    private static func place(_ place: LedgerGroup.Place) -> String {
        switch place {
        case .start: "start"
        case .session: "session"
        case .unlisted: "unlisted"
        }
    }

    private static func line(_ line: LedgerLine) -> Line {
        func made(_ type: String, entered: Int? = nil, item: String? = nil, marks: [Mark]? = nil) -> Line {
            Line(type: type, amount: line.amount, balance: line.balance, entered: entered, item: item, marks: marks)
        }
        return switch line.entry {
        case .startingFunds(let amount): made("startingFunds", entered: amount)
        case .earned(let amount): made("earned", entered: amount)
        case .notCounted(let amount): made("notCounted", entered: amount)
        case .earnedIncome(let amount): made("earnedIncome", entered: amount)
        case let .purchase(purchase, marks): made("purchase", item: purchase.name, marks: marks.map(mark))
        case .sale(let purchase): made("sale", item: purchase.name)
        }
    }

    private static func mark(_ mark: LegalityMark) -> Mark {
        switch mark {
        case let .aboveLevel(itemLevel, limit):
            Mark(type: "aboveLevel", itemLevel: itemLevel, limit: limit, rarity: nil)
        case .notCommon(let rarity):
            Mark(type: "notCommon", itemLevel: nil, limit: nil, rarity: rarity.rawValue)
        }
    }
}

struct WhoCanPlayVector: Encodable, Equatable {
    struct Candidate: Encodable, Equatable {
        let number: String
        let name: String
        let level: Int
        let eligibility: String
        /// The day the character played it, for "alreadyPlayed".
        let playedOn: String?
    }

    let adventure: String
    let campaign: String
    let lowestLevel: Int?
    let highestLevel: Int?
    /// In the app's order: those who can play first, then by level, then by name.
    let candidates: [Candidate]

    init(_ adventure: AdventureEntry, roster: CharacterRoster) {
        self.adventure = adventure.title
        campaign = adventure.campaign.shortName
        lowestLevel = adventure.levelRange?.lowest
        highestLevel = adventure.levelRange?.highest
        candidates = AdventureFinder.candidates(for: adventure, in: roster).map { candidate in
            let (eligibility, playedOn): (String, String?) = switch candidate.eligibility {
            case .eligible: ("eligible", nil)
            case .alreadyPlayed(let date): ("alreadyPlayed", PortVectors.day(date))
            case .outsideLevels: ("outsideLevels", nil)
            }
            return Candidate(number: candidate.character.id, name: candidate.character.name,
                             level: candidate.character.level.level, eligibility: eligibility, playedOn: playedOn)
        }
    }
}
