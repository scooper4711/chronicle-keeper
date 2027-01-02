import ChronicleKeeperKit
import Foundation

/// purchases.csv: what each character bought and sold.
public enum PurchasesFile {
    public static let name = "purchases.csv"

    public enum Heading: String, CaseIterable {
        case character = "Character", item = "Item", price = "Price", quantity = "Quantity"
        case boughtAfter = "Bought After", soldAfter = "Sold After", level = "Level", rarity = "Rarity"
        case accessKind = "Access Kind", accessID = "Access ID", accessSource = "Access Source"
        case accessCharacter = "Access Character"
        case itemID = "Item ID", purchaseID = "Purchase ID", added = "Added"
        case boughtAfterID = "Bought After ID", soldAfterID = "Sold After ID"
    }

    public static var headings: [String] { Heading.allCases.map(\.rawValue) }

    /// One purchase as the file has it. The row's number is the spreadsheet's.
    public struct Row: Hashable, Sendable {
        public let number: Int
        public let character: Cell<String>
        public let item: Cell<String>
        /// The price of one.
        public let price: Cell<Amount>
        public let quantity: Cell<Int>
        public let boughtAfter: Cell<LedgerPlace>
        public let soldAfter: Cell<LedgerPlace>
        public let level: Cell<Int>
        public let rarity: Cell<Rarity>
        /// An `AccessLink.Kind`'s raw value, or a word a newer version wrote, kept as it is.
        public let accessKind: Cell<String>
        public let accessID: Cell<String>
        public let accessSource: Cell<String>
        public let accessCharacter: Cell<String>
        public let itemID: Cell<String>
        public let purchaseID: Cell<String>
        public let added: Cell<Date>
        /// The session's key, or `LedgerPlace.startWord`.
        public let boughtAfterID: Cell<String>
        public let soldAfterID: Cell<String>
    }

    public static func data(of characters: [CharacterRecord]) -> Data {
        CSVText.data(of: [headings] + characters.flatMap(rows))
    }

    public static func rows(in table: CSVTable, answers: FileAnswers = FileAnswers()) -> [Row] {
        let parser = CellParser(
            table: table, numbers: [Heading.price, .quantity, .level].map(\.rawValue),
            days: [Heading.boughtAfter, .soldAfter].map(\.rawValue), answers: answers)
        return table.lines.map { Row(line: $0, parser: parser) }
    }

    private static func rows(of character: CharacterRecord) -> [[String]] {
        let places = PlaceWriter(character: character)
        let purchases = character.settings.wealth.purchases.values.sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }
        return purchases.map { purchase in
            let cells = cells(of: purchase, character: character, places: places)
            return Heading.allCases.map { cells[$0] ?? "" }
        }
    }

    private static func cells(
        of purchase: Purchase, character: CharacterRecord, places: PlaceWriter
    ) -> [Heading: String] {
        let link = purchase.accessLink
        return [
            .character: character.id, .item: purchase.name,
            .price: Amount(copper: purchase.unitPrice, in: character.currency).description,
            .quantity: String(purchase.quantity),
            .boughtAfter: places.text(of: purchase.boughtAfter),
            .soldAfter: purchase.soldAfter.map(places.text) ?? "",
            .level: String(purchase.level), .rarity: purchase.rarity.rawValue.capitalized,
            .accessKind: link?.kind.rawValue ?? "", .accessID: link?.sourceID ?? "",
            .accessSource: link?.sourceName ?? "",
            .accessCharacter: link?.characterName ?? "",
            .itemID: purchase.itemID, .purchaseID: purchase.id, .added: MomentText.text(of: purchase.addedAt),
            .boughtAfterID: PlaceWriter.id(of: purchase.boughtAfter),
            .soldAfterID: purchase.soldAfter.map(PlaceWriter.id) ?? ""
        ]
    }
}

extension PurchasesFile.Row {
    fileprivate init(line: CSVTable.Line, parser: CellParser) {
        func text(_ heading: PurchasesFile.Heading) -> Cell<String> {
            parser.shortText(heading.rawValue, in: line)
        }
        number = line.number
        character = parser.text(PurchasesFile.Heading.character.rawValue, in: line)
        item = text(.item)
        price = parser.amount(PurchasesFile.Heading.price.rawValue, in: line)
        quantity = parser.whole(PurchasesFile.Heading.quantity.rawValue, in: line, within: Purchase.quantities)
        boughtAfter = parser.place(PurchasesFile.Heading.boughtAfter.rawValue, in: line)
        soldAfter = parser.place(PurchasesFile.Heading.soldAfter.rawValue, in: line)
        level = parser.whole(PurchasesFile.Heading.level.rawValue, in: line, within: Purchase.levels)
        rarity = parser.word(PurchasesFile.Heading.rarity.rawValue, in: line)
        accessKind = text(.accessKind)
        accessID = text(.accessID)
        accessSource = text(.accessSource)
        accessCharacter = text(.accessCharacter)
        itemID = text(.itemID)
        purchaseID = text(.purchaseID)
        added = parser.moment(PurchasesFile.Heading.added.rawValue, in: line)
        boughtAfterID = text(.boughtAfterID)
        soldAfterID = text(.soldAfterID)
    }

    /// The purchase as a row of our own backup has it. `existing` is the app's purchase with the same ID, whose
    /// values stay where the file has no column for them. Nil when the line has to wait: it has no ID, it lacks what
    /// every purchase has, or something in it can't be read.
    public func restored(over existing: Purchase?, in currency: Currency) -> Purchase? {
        let price = price.map { $0.copper(in: currency) }
        guard troubles.isEmpty, price.isReadable, let id = purchaseID.value, existing.map({ $0.id == id }) ?? true,
              let name = item.value ?? existing?.name, let unitPrice = price.value ?? existing?.unitPrice,
              let bought = boughtAfterID.value.map(LedgerPlace.key) ?? existing?.boughtAfter else { return nil }
        var purchase = existing
            ?? Purchase(id: id, name: name, unitPrice: unitPrice, addedAt: added.value ?? .distantPast)
        (purchase.name, purchase.unitPrice, purchase.boughtAfter) = (name, unitPrice, bought)
        if let added = added.value { purchase.addedAt = added }
        itemID.settle { purchase.itemID = $0 ?? "" }
        quantity.settle { purchase.quantity = $0 ?? 1 }
        level.settle { purchase.level = $0 ?? 0 }
        rarity.settle { purchase.rarity = $0 ?? .common }
        soldAfterID.settle { purchase.soldAfter = $0.map(LedgerPlace.key) }
        accessKind.settle { kind in purchase.accessLink = kind.map { link(kind: $0, over: purchase.accessLink) } }
        return purchase
    }

    /// The link of this kind. The names of a missing column and a newer version's fields come from the link the app
    /// has, when that one names the same source.
    private func link(kind: String, over existing: AccessLink?) -> AccessLink {
        let kind = AccessLink.Kind(rawValue: kind)
        let sourceID = accessID.value ?? existing?.sourceID ?? ""
        let isSame = existing?.kind == kind && existing?.sourceID == sourceID
        var link = (isSame ? existing : nil)
            ?? AccessLink(kind: kind, sourceID: sourceID, sourceName: "", characterName: "")
        accessSource.settle { link.sourceName = $0 ?? "" }
        accessCharacter.settle { link.characterName = $0 ?? "" }
        return link
    }

    /// The cells that can't be taken as they are.
    public var troubles: [CellTrouble] {
        typealias Heading = PurchasesFile.Heading
        return [
            item.trouble(under: Heading.item), price.trouble(under: Heading.price, asking: .decimalMark),
            quantity.trouble(under: Heading.quantity, asking: .decimalMark),
            boughtAfter.trouble(under: Heading.boughtAfter, asking: .dayOrder),
            soldAfter.trouble(under: Heading.soldAfter, asking: .dayOrder),
            level.trouble(under: Heading.level, asking: .decimalMark), rarity.trouble(under: Heading.rarity),
            added.trouble(under: Heading.added), accessKind.trouble(under: Heading.accessKind),
            accessID.trouble(under: Heading.accessID), accessSource.trouble(under: Heading.accessSource),
            accessCharacter.trouble(under: Heading.accessCharacter), itemID.trouble(under: Heading.itemID),
            purchaseID.trouble(under: Heading.purchaseID), boughtAfterID.trouble(under: Heading.boughtAfterID),
            soldAfterID.trouble(under: Heading.soldAfterID)
        ].compactMap { $0 }
    }
}

/// Writes where a purchase belongs, twice: for people, and as the exact session for a restore.
struct PlaceWriter {
    private let places: [String: String]

    init(character: CharacterRecord) {
        var seen: Set<String> = []
        var places: [String: String] = [:]
        // Oldest first, as an adventure's number means the first time it was played.
        for progress in character.sessions.reversed() {
            let code = AdventureClassifier.code(of: progress.session.adventure)
            if let code, seen.insert(code).inserted {
                places[progress.session.keyWithinCharacter] = ScenarioText.text(ofCode: code)
            } else {
                places[progress.session.keyWithinCharacter] = progress.date.day.map(PaizoDay.text) ?? ""
            }
        }
        self.places = places
    }

    /// Empty for a session paizo.com no longer lists: only its ID is known.
    func text(of key: String) -> String { key.isEmpty ? LedgerPlace.startWord : places[key] ?? "" }

    static func id(of key: String) -> String { key.isEmpty ? LedgerPlace.startWord : key }
}

/// The day a session was played on, as paizo.com dates it: midnight on the United States' west coast.
public enum PaizoDay {
    public static func text(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return SheetDay.text(of: date, calendar: calendar)
    }
}
