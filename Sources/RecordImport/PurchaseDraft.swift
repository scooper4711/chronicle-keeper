import ChronicleKeeperKit
import Foundation
import RecordFiles

typealias PurchaseLine = AskedLine<PurchasesFile.Row>

/// A line as the purchase it would be.
struct PurchaseDraft {
    let line: PurchaseLine
    var purchase: Purchase
    var notes: [LineNote] = []
    var boughtAfter: Landing
    var soldAfter: Landing?
    /// The counted Chronicle numbers it was placed by.
    var countedNumbers: [Int] = []
}

/// Makes drafts of one character's lines.
struct PurchaseReader {
    private typealias Heading = PurchasesFile.Heading

    let character: CharacterRecord
    let game: ItemGame
    let items: ItemFinder
    let places: PlaceFinder
    let now: Date

    func draft(of line: PurchaseLine) throws(Stop) -> PurchaseDraft {
        let row = line.row
        // The places have answers of their own.
        let answered = [.boughtAfter, .soldAfter, typedPrice(of: line).map { _ in Heading.price }]
            .compactMap { $0?.rawValue }
        if let trouble = row.troubles.first(where: { !answered.contains($0.heading) }) { throw Stop(trouble) }
        guard let name = row.item.value else { throw .waits(.missing(heading: Heading.item.rawValue)) }
        let found = items.item(id: row.itemID.value, name: name, game: game)
        var notes: [LineNote] = []
        let price = try price(of: line, item: found, notes: &notes)
        let (bought, sold) = try places(of: line)
        var purchase = Purchase(
            id: line.ownID, itemID: found?.item.id ?? "", name: found?.name ?? name,
            level: row.level.value ?? found?.item.level ?? 0, rarity: row.rarity.value ?? found?.item.rarity ?? .common,
            unitPrice: price, quantity: row.quantity.value ?? 1, boughtAfter: bought.landing.key,
            addedAt: row.added.value ?? now)
        purchase.soldAfter = sold?.landing.key
        purchase.accessLink = row.accessLink
        if found == nil {
            notes.append(.notInList)
            if row.level.value == nil || row.rarity.value == nil { notes.append(.noLevelOrRarity) }
        }
        return PurchaseDraft(
            line: line, purchase: purchase, notes: notes + unknownIDs(in: row), boughtAfter: bought.landing,
            soldAfter: sold?.landing, countedNumbers: [bought.countedNumber, sold?.countedNumber].compactMap { $0 })
    }

    private func price(
        of line: PurchaseLine, item: ItemFinder.Found?, notes: inout [LineNote]
    ) throws(Stop) -> Int {
        if let typed = typedPrice(of: line) { return typed }
        let currency = CampaignRules(campaign: character.campaign).currency
        if let price = try line.row.price.copper(in: currency, under: Heading.price) { return price }
        guard let item else { throw .waits(.needsPrice) }
        guard item.hasCount else { throw .waits(.priceIsForSeveral(count: item.item.batchSize)) }
        notes.append(.listPrice)
        return item.item.price
    }

    /// What the player typed for the line, unless it is more than one amount may be.
    private func typedPrice(of line: PurchaseLine) -> Int? {
        let currency = CampaignRules(campaign: character.campaign).currency
        return line.answer.price.flatMap { price in
            (0...Money.largestAmount * Money.copper(perUnitOf: currency)).contains(price) ? price : nil
        }
    }

    private func places(
        of line: PurchaseLine
    ) throws(Stop) -> (bought: PlaceFinder.Found, sold: PlaceFinder.Found?) {
        let row = line.row
        let bought = try places.place(.init(
            heading: .boughtAfter, cell: row.boughtAfter, id: row.boughtAfterID, answer: line.answer.boughtAfter))
        let sale = PlaceFinder.Question(
            heading: .soldAfter, cell: row.soldAfter, id: row.soldAfterID, answer: line.answer.soldAfter,
            notBefore: bought.landing.key)
        return (bought, sale.isEmpty ? nil : try places.place(sale))
    }

    private func unknownIDs(in row: PurchasesFile.Row) -> [LineNote] {
        var unknown: [Heading] = []
        if let id = row.purchaseID.value, character.settings.wealth.purchases[id] == nil { unknown.append(.purchaseID) }
        for (cell, heading) in [(row.boughtAfterID, Heading.boughtAfterID), (row.soldAfterID, .soldAfterID)] {
            guard let id = cell.value, !places.isListed(LedgerPlace.key(ofID: id)) else { continue }
            unknown.append(heading)
        }
        return unknown.map { .unknownID(heading: $0.rawValue) }
    }
}

private extension PlaceFinder.Question {
    /// Nothing says it was sold.
    var isEmpty: Bool {
        answer == nil && id.value == nil && (cell == .empty || cell == .missing)
    }
}

extension PurchasesFile.Row {
    /// What gave access to the item, for a line from a file the app wrote.
    fileprivate var accessLink: AccessLink? {
        guard let kind = accessKind.value, let source = accessID.value else { return nil }
        return AccessLink(
            kind: AccessLink.Kind(rawValue: kind), sourceID: source, sourceName: accessSource.value ?? "",
            characterName: accessCharacter.value ?? "")
    }
}
