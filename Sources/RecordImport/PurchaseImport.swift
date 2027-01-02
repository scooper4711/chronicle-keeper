import ChronicleKeeperKit
import Foundation
import RecordFiles

/// Works out what the lines of one purchases.csv change.
struct PurchaseImport {
    private(set) var reports: [LineReport] = []
    private(set) var numbers: [CountedNumbers] = []
    private(set) var changes: [CharacterChange] = []
    private let items: ItemFinder
    private let confirmed: [String: [Int: String]]
    private let now: Date

    init(_ lines: [PurchaseLine], into record: ImportRecord, confirmed: [String: [Int: String]], now: Date) {
        items = record.items
        self.confirmed = confirmed
        self.now = now
        let sorted = CharacterSorter(record.roster.characters).sort(lines) { ($0.character, $0.shownText) }
        reports = sorted.stopped
        for (character, lines) in sorted.byCharacter { add(lines, of: character) }
    }

    private mutating func add(_ lines: [PurchaseLine], of character: CharacterRecord) {
        guard let game = ItemGame(campaign: character.campaign) else {
            for line in lines { report(line, of: character, as: .refused(.noLedger)) }
            return
        }
        let places = PlaceFinder(character)
        let reader = PurchaseReader(character: character, game: game, items: items, places: places, now: now)
        var drafts: [PurchaseDraft] = []
        for line in lines {
            do throws(Stop) { drafts.append(try reader.draft(of: line)) } catch {
                report(line, of: character, as: error.outcome)
            }
        }
        let settled = withConfirmedNumbers(drafts, of: character, places: places)
        let matcher = PurchaseMatcher(character.settings.wealth.purchases, lines: lines)
        settle(settled, of: character, places: places, matcher: matcher)
    }

    /// The drafts whose numbers the player knows or has confirmed. The others wait, and are asked about together.
    private mutating func withConfirmedNumbers(
        _ drafts: [PurchaseDraft], of character: CharacterRecord, places: PlaceFinder
    ) -> [PurchaseDraft] {
        var open: [Int: Landing] = [:]
        var waiting = 0
        let settled = drafts.filter { draft in
            let unconfirmed = draft.countedNumbers.filter { number in
                confirmed[character.id]?[number] != places.landing(ofCounted: number)?.key
            }
            guard !unconfirmed.isEmpty else { return true }
            waiting += 1
            for number in unconfirmed { open[number] = places.landing(ofCounted: number) }
            report(draft.line, of: character, as: .waits(.countedNumber), draft: draft)
            return false
        }
        if waiting > 0 {
            let asked = open.sorted { $0.key < $1.key }.map { CountedNumbers.Number(number: $0.key, session: $0.value) }
            numbers.append(CountedNumbers(character: character.id, numbers: asked, lines: waiting))
        }
        return settled
    }

    private mutating func settle(
        _ drafts: [PurchaseDraft], of character: CharacterRecord, places: PlaceFinder, matcher: PurchaseMatcher
    ) {
        let purchases = character.settings.wealth.purchases
        var matcher = matcher
        let results = matcher.match(drafts)
        var change = CharacterChange(character: character.id)
        let limit = ImportLimits.perCharacter
        for draft in drafts {
            switch results[draft.line.ownID] ?? .new {
            case .new where purchases.count + change.added.count >= limit:
                report(draft.line, of: character, as: .refused(.tooManyForCharacter(limit: limit)), draft: draft)
            case .new:
                change.added.append(draft.purchase)
                report(draft.line, of: character, as: .adds, draft: draft)
            case .has(let purchase):
                if let filled = fill(purchase, from: draft, of: character, order: places.order) {
                    change.filled.append(filled)
                }
            case .cameFromHere(let purchase):
                var draft = draft
                draft.notes = purchase == draft.purchase.added(at: purchase.addedAt) ? [] : [.changedSince]
                report(draft.line, of: character, as: .isThere, draft: draft)
            case .shared(let purchase):
                report(draft.line, of: character, as: .waits(.samePurchaseTwice(name: purchase.name)), draft: draft)
            case .elsewhere(let purchase):
                let place = places.landing(purchase.boughtAfter)
                report(draft.line, of: character, as: .waits(.atAnotherPlace(place)), draft: draft)
            }
        }
        if !change.isEmpty { changes.append(change) }
    }

    /// The purchase the app has with the sale and the access it lacks; nil when the line brings neither.
    private mutating func fill(
        _ purchase: Purchase, from draft: PurchaseDraft, of character: CharacterRecord, order: LedgerOrder
    ) -> Purchase? {
        typealias Heading = PurchasesFile.Heading
        var (filled, draft, headings) = (purchase, draft, [String]())
        if let sold = draft.purchase.soldAfter, sold != purchase.soldAfter {
            if purchase.soldAfter == nil, order.position(of: sold) >= order.position(of: purchase.boughtAfter) {
                filled.soldAfter = sold
                headings.append(Heading.soldAfter.rawValue)
            } else {
                draft.notes.append(.keeps(heading: Heading.soldAfter.rawValue))
            }
        }
        if purchase.accessLink == nil, let link = draft.purchase.accessLink {
            filled.accessLink = link
            headings.append(Heading.accessID.rawValue)
        }
        draft.notes += differences(of: draft, from: purchase).map { .keeps(heading: $0.rawValue) }
        // What the line would have brought as a new purchase doesn't matter.
        draft.notes.removeAll { [.listPrice, .notInList, .noLevelOrRarity].contains($0) }
        report(draft.line, of: character, as: headings.isEmpty ? .isThere : .fills(headings), draft: draft)
        return headings.isEmpty ? nil : filled
    }

    /// Where the line says something else than the purchase its ID names. An empty cell says nothing.
    private func differences(of draft: PurchaseDraft, from purchase: Purchase) -> [PurchasesFile.Heading] {
        let (row, line) = (draft.line.row, draft.purchase)
        let differs: [(PurchasesFile.Heading, Bool)] = [
            (.item, PlainText.ofItem(line.name) != PlainText.ofItem(purchase.name)),
            (.price, row.price.value != nil && line.unitPrice != purchase.unitPrice),
            (.quantity, row.quantity.value != nil && line.quantity != purchase.quantity),
            (.boughtAfter, row.boughtAfter.value != nil && line.boughtAfter != purchase.boughtAfter),
            (.level, row.level.value != nil && line.level != purchase.level),
            (.rarity, row.rarity.value != nil && line.rarity != purchase.rarity)
        ]
        return differs.filter(\.1).map(\.0)
    }

    private mutating func report(
        _ line: PurchaseLine, of character: CharacterRecord, as outcome: LineOutcome, draft: PurchaseDraft? = nil
    ) {
        var report = line.report(line.row.shownText, outcome: outcome)
        report.character = character.id
        report.notes = draft?.notes ?? []
        report.boughtAfter = draft?.boughtAfter
        report.soldAfter = draft?.soldAfter
        reports.append(report)
    }
}

private extension Purchase {
    /// The same one, added at another time.
    func added(at date: Date) -> Purchase {
        var copy = self
        copy.addedAt = date
        return copy
    }
}

extension PurchasesFile.Row {
    /// The item as the file has it.
    var shownText: String { item.value ?? "" }
}
