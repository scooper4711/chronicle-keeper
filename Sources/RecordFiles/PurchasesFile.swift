import ChronicleKeeperKit
import Foundation

/// purchases.csv: what each character bought and sold.
public enum PurchasesFile {
    public static let name = "purchases.csv"

    enum Heading: String, CaseIterable {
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
        public let access: AccessLink?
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
            .character: character.id, .item: FormulaGuard.guarded(purchase.name),
            .price: Amount(copper: purchase.unitPrice, in: character.currency).description,
            .quantity: String(purchase.quantity),
            .boughtAfter: places.text(of: purchase.boughtAfter),
            .soldAfter: purchase.soldAfter.map { $0.isEmpty ? LedgerPlace.startWord : places.text(of: $0) } ?? "",
            .level: String(purchase.level), .rarity: purchase.rarity.rawValue.capitalized,
            .accessKind: link?.kind.rawValue ?? "", .accessID: link?.sourceID ?? "",
            .accessSource: FormulaGuard.guarded(link?.sourceName ?? ""),
            .accessCharacter: FormulaGuard.guarded(link?.characterName ?? ""),
            .itemID: purchase.itemID, .purchaseID: purchase.id, .added: MomentText.text(of: purchase.addedAt),
            .boughtAfterID: PlaceWriter.id(of: purchase.boughtAfter),
            .soldAfterID: purchase.soldAfter.map(PlaceWriter.id) ?? ""
        ]
    }
}

extension PurchasesFile.Row {
    fileprivate init(line: CSVTable.Line, parser: CellParser) {
        func text(_ heading: PurchasesFile.Heading) -> Cell<String> { parser.text(heading.rawValue, in: line) }
        number = line.number
        character = text(.character)
        item = text(.item)
        price = parser.amount(PurchasesFile.Heading.price.rawValue, in: line)
        quantity = parser.whole(PurchasesFile.Heading.quantity.rawValue, in: line)
        boughtAfter = parser.place(PurchasesFile.Heading.boughtAfter.rawValue, in: line)
        soldAfter = parser.place(PurchasesFile.Heading.soldAfter.rawValue, in: line)
        level = parser.whole(PurchasesFile.Heading.level.rawValue, in: line)
        rarity = parser.word(PurchasesFile.Heading.rarity.rawValue, in: line, as: Rarity.self)
        access = text(.accessKind).value.map { kind in
            AccessLink(
                kind: AccessLink.Kind(rawValue: kind), sourceID: text(.accessID).value ?? "",
                sourceName: text(.accessSource).value ?? "", characterName: text(.accessCharacter).value ?? "")
        }
        itemID = text(.itemID)
        purchaseID = text(.purchaseID)
        added = parser.moment(PurchasesFile.Heading.added.rawValue, in: line)
        boughtAfterID = text(.boughtAfterID)
        soldAfterID = text(.soldAfterID)
    }

    /// The purchase of a row that our own backup wrote; nil for a row without the IDs or the values every purchase
    /// has, which has to be matched instead.
    public func backedUpPurchase(in currency: Currency) -> Purchase? {
        guard let id = purchaseID.value, let name = item.value, let bought = boughtAfterID.value,
              let price = price.value?.copper(in: currency) else { return nil }
        var purchase = Purchase(
            id: id, itemID: itemID.value ?? "", name: name, level: level.value ?? 0, rarity: rarity.value ?? .common,
            unitPrice: price, quantity: quantity.value ?? 1, boughtAfter: PlaceWriter.key(ofID: bought),
            addedAt: added.value ?? .distantPast)
        purchase.soldAfter = soldAfterID.value.map(PlaceWriter.key)
        purchase.accessLink = access
        return purchase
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

    /// Empty for starting gold, and for a session paizo.com no longer lists.
    func text(of key: String) -> String { places[key] ?? "" }

    static func id(of key: String) -> String { key.isEmpty ? LedgerPlace.startWord : key }
    static func key(ofID id: String) -> String { id.lowercased() == LedgerPlace.startWord ? "" : id }
}

/// The day a session was played on, as paizo.com dates it: midnight on the United States' west coast.
enum PaizoDay {
    static func text(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .gmt
        return SheetDay.text(of: date, calendar: calendar)
    }
}
