import ChronicleNumbers
import Foundation
import KeptFields

/// How freely an item can be bought: only common items need no Access.
public enum Rarity: String, Hashable, Codable, Sendable, CaseIterable {
    case common, uncommon, rare, unique

    /// Reads a rarity from the item data or a newer version; anything unknown counts as uncommon, so it is marked
    /// rather than passed as common.
    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        self = Rarity(rawValue: text.lowercased()) ?? .uncommon
    }
}

/// Something a character bought, and its sale if it was sold (R5.3, R5.4). The item's name, level, rarity and price
/// are copied in, so the row reads the same without the item data or after it changes.
public struct Purchase: Hashable, Codable, Sendable, Identifiable {
    /// What the editor and a file take. No item of the games is above level 30.
    public static let quantities = 1...999
    public static let levels = 0...30

    public let id: String
    /// The item's ID in the item data; empty for an item typed by hand.
    public var itemID: String
    public var name: String
    public var level: Int
    public var rarity: Rarity
    /// The price of one, in copper.
    public var unitPrice: Int
    public var quantity: Int
    /// The `PlayedSession.keyWithinCharacter` of the adventure it was bought after; empty for starting gold.
    public var boughtAfter: String
    /// The key of the adventure it was sold after; nil while the character still has it.
    public var soldAfter: String?
    /// When it was added, which orders the purchases made after the same adventure.
    public var addedAt: Date
    /// The boon or Chronicle Sheet the user says makes it legal (R5.10); nil when it has none. Selling the purchase
    /// keeps it.
    public var accessLink: AccessLink?
    /// Fields a newer version saved that this one doesn't know; written back as they were.
    public var unknownFields = UnknownFields()

    public init(
        id: String = UUID().uuidString, itemID: String = "", name: String, level: Int = 0, rarity: Rarity = .common,
        unitPrice: Int, quantity: Int = 1, boughtAfter: String = "", addedAt: Date = Date()
    ) {
        self.id = id
        self.itemID = itemID
        self.name = name
        self.level = level
        self.rarity = rarity
        self.unitPrice = unitPrice
        self.quantity = quantity
        self.boughtAfter = boughtAfter
        soldAfter = nil
        // Whole seconds, so the date reads back equal from every file and record it is saved in.
        self.addedAt = Date(timeIntervalSince1970: addedAt.timeIntervalSince1970.rounded(.down))
    }

    /// What it cost, in copper.
    public var cost: Int { unitPrice * quantity }

    /// What selling it gives back: half of what was paid ("Selling Gear"), rounded down to the copper.
    public var saleValue: Int { cost / 2 }

    public var isSold: Bool { soldAfter != nil }
}

extension Purchase {
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case id, itemID, name, level, rarity, unitPrice, quantity, boughtAfter, soldAfter, addedAt, accessLink
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        itemID = try values.decodeIfPresent(String.self, forKey: .itemID) ?? ""
        name = try values.decode(String.self, forKey: .name)
        level = try values.decodeIfPresent(Int.self, forKey: .level) ?? 0
        rarity = try values.decodeIfPresent(Rarity.self, forKey: .rarity) ?? .common
        unitPrice = try values.decode(Int.self, forKey: .unitPrice)
        quantity = try values.decodeIfPresent(Int.self, forKey: .quantity) ?? 1
        boughtAfter = try values.decodeIfPresent(String.self, forKey: .boughtAfter) ?? ""
        soldAfter = try values.decodeIfPresent(String.self, forKey: .soldAfter)
        addedAt = try values.decodeIfPresent(Date.self, forKey: .addedAt) ?? .distantPast
        accessLink = try values.decodeIfPresent(AccessLink.self, forKey: .accessLink)
        unknownFields = try UnknownFields(from: decoder, known: Set(CodingKeys.allCases.map(\.stringValue)))
    }

    public func encode(to encoder: Encoder) throws {
        try unknownFields.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(id, forKey: .id)
        try values.encode(itemID, forKey: .itemID)
        try values.encode(name, forKey: .name)
        try values.encode(level, forKey: .level)
        try values.encode(rarity, forKey: .rarity)
        try values.encode(unitPrice, forKey: .unitPrice)
        try values.encode(quantity, forKey: .quantity)
        try values.encode(boughtAfter, forKey: .boughtAfter)
        try values.encodeIfPresent(soldAfter, forKey: .soldAfter)
        try values.encode(addedAt, forKey: .addedAt)
        try values.encodeIfPresent(accessLink, forKey: .accessLink)
    }
}

/// Where each adventure falls in the order credit was banked, so a sale can be kept after its purchase.
/// Starting gold (the empty key) comes first; a key no adventure has any more comes last.
public struct LedgerOrder: Sendable {
    private let positions: [String: Int]
    /// The keys of repeats no Replay covers (R5.12): nothing in them can be sold.
    private let locked: Set<String>

    /// `keys` are the adventures' `keyWithinCharacter`, oldest first by `SessionProgress.applyOrder`.
    public init(keys: [String], locked: Set<String> = []) {
        var positions = [String: Int]()
        for (index, key) in keys.enumerated() where positions[key] == nil { positions[key] = index + 1 }
        positions[""] = 0
        self.positions = positions
        self.locked = locked
    }

    /// Whether the key is starting gold or one of the adventures.
    public func contains(_ key: String) -> Bool {
        positions[key] != nil
    }

    /// Whether the key is a repeat no Replay covers (R5.12).
    public func isLocked(_ key: String) -> Bool {
        locked.contains(key)
    }

    public func position(of key: String) -> Int {
        positions[key] ?? Int.max
    }

    /// The later of two keys.
    public func later(_ first: String, _ second: String) -> String {
        position(of: second) > position(of: first) ? second : first
    }
}

/// A character's ledger as the user entered it (R5): the starting funds when they changed them, the gold each
/// adventure gave, and the purchases.
public struct CharacterWealth: Hashable, Codable, Sendable {
    /// The starting funds in copper when the user changed them; nil means the campaign's amount (R5.1).
    public var startingFunds: Int?
    /// Gold entered per adventure, in copper, keyed by `PlayedSession.keyWithinCharacter`. A missing key is an
    /// empty field, which counts as nothing (R5.2).
    public var earned: [String: Int]
    public var purchases: [String: Purchase]
    /// What was read from each adventure's chronicle sheet (R1.10), keyed like `earned`. It isn't money, but it
    /// is kept here because the ledger's JSON is the user's data that every version leaves whole (design.md, "The
    /// ledger's storage").
    public var sheetReadings: [String: SheetReading] = [:]
    /// The repeats (R2.12) the user covered with a Replay, keyed like `earned`: each then counts normally. A Replay
    /// is the user's own record, as paizo.com shows Replays only as a count, so it is kept with the ledger.
    public var replays: [String: Bool] = [:]
    /// Income earned after each adventure and not on its chronicle sheet (R5.14), in copper, keyed like `earned`.
    /// The sheet's own Earn Income box is part of `earned` (R5.2).
    public var earnedIncome: [String: Int] = [:]
    /// The level of the pregen each adventure was played as (R2.13), keyed like `earned`; none means the character
    /// itself. It's a credit rule's input, not money, but it's kept here for the reason `replays` is: an older
    /// version rewrites `CharacterSettings` (and its `SessionOverride`s) without the fields it doesn't know, while
    /// the ledger's JSON keeps them whole. Moving it into `SessionOverride` would let an older device erase it.
    public var pregenLevels: [String: Int] = [:]
    /// When the player chose to apply a credit given to a 1st-level character below its adventure's range (R2.13):
    /// a `CreditTiming`'s raw value, keyed like `earned`. Kept as text, so a value a later version adds stays in the
    /// file; read it through `creditTiming(of:)`. A choice stays even when it equals the default.
    public var creditTimings: [String: String] = [:]
    /// The Chronicle numbers the player typed (#308), keyed like `earned`. A number the app only counts is never
    /// saved: a session reported late would make it wrong.
    public var chronicleNumbers: [String: Int] = [:]
    /// Fields a newer version saved that this one doesn't know; written back as they were.
    public var unknownFields = UnknownFields()

    public init(startingFunds: Int? = nil, earned: [String: Int] = [:], purchases: [String: Purchase] = [:]) {
        self.startingFunds = startingFunds
        self.earned = earned
        self.purchases = purchases
    }

    public var isEmpty: Bool { self == CharacterWealth() }

    public mutating func add(_ purchase: Purchase) {
        purchases[purchase.id] = purchase
    }

    public mutating func remove(_ id: String) {
        purchases[id] = nil
    }

    /// Moves a purchase to after another adventure (R5.5). A purchase moved past its own sale takes the sale along.
    public mutating func move(_ id: String, to key: String, in order: LedgerOrder) {
        guard var purchase = purchases[id] else { return }
        purchase.boughtAfter = key
        purchase.soldAfter = purchase.soldAfter.map { order.later(key, $0) }
        purchases[id] = purchase
    }

    /// Sells a purchase after an adventure, or moves its sale there. A sale is never placed before its purchase:
    /// one asked for earlier lands with the purchase (R5.4, R5.5).
    public mutating func sell(_ id: String, after key: String, in order: LedgerOrder) {
        guard var purchase = purchases[id] else { return }
        purchase.soldAfter = order.later(purchase.boughtAfter, key)
        purchases[id] = purchase
    }

    public mutating func undoSale(of id: String) {
        purchases[id]?.soldAfter = nil
    }

    /// Says that a boon or Chronicle Sheet makes a purchase legal (R5.10), in place of any it was linked to.
    public mutating func link(_ id: String, to link: AccessLink) {
        purchases[id]?.accessLink = link
    }

    public mutating func unlink(_ id: String) {
        purchases[id]?.accessLink = nil
    }
}

extension CharacterWealth {
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case startingFunds, earned, purchases, sheetReadings, replays, earnedIncome, pregenLevels, creditTimings
        case chronicleNumbers
    }

    /// Reads a ledger written by any version: a field missing gets its default, and one this version doesn't
    /// know is kept.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            startingFunds: try values.decodeIfPresent(Int.self, forKey: .startingFunds),
            earned: try values.decodeIfPresent([String: Int].self, forKey: .earned) ?? [:],
            purchases: try values.decodeIfPresent([String: Purchase].self, forKey: .purchases) ?? [:])
        sheetReadings = try values.decodeIfPresent([String: SheetReading].self, forKey: .sheetReadings) ?? [:]
        replays = try values.decodeIfPresent([String: Bool].self, forKey: .replays) ?? [:]
        earnedIncome = try values.decodeIfPresent([String: Int].self, forKey: .earnedIncome) ?? [:]
        pregenLevels = try values.decodeIfPresent([String: Int].self, forKey: .pregenLevels) ?? [:]
        creditTimings = try values.decodeIfPresent([String: String].self, forKey: .creditTimings) ?? [:]
        chronicleNumbers = (try values.decodeIfPresent([String: Int].self, forKey: .chronicleNumbers) ?? [:])
            .filter { ChronicleNumbers.allowed.contains($0.value) }
        unknownFields = try UnknownFields(from: decoder, known: Set(CodingKeys.allCases.map(\.stringValue)))
    }

    public func encode(to encoder: Encoder) throws {
        try unknownFields.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(startingFunds, forKey: .startingFunds)
        try values.encode(earned, forKey: .earned)
        try values.encode(purchases, forKey: .purchases)
        // Left out while empty, so a ledger without sheets is saved as before.
        if !sheetReadings.isEmpty { try values.encode(sheetReadings, forKey: .sheetReadings) }
        if !replays.isEmpty { try values.encode(replays, forKey: .replays) }
        if !earnedIncome.isEmpty { try values.encode(earnedIncome, forKey: .earnedIncome) }
        if !pregenLevels.isEmpty { try values.encode(pregenLevels, forKey: .pregenLevels) }
        if !creditTimings.isEmpty { try values.encode(creditTimings, forKey: .creditTimings) }
        if !chronicleNumbers.isEmpty { try values.encode(chronicleNumbers, forKey: .chronicleNumbers) }
    }
}
