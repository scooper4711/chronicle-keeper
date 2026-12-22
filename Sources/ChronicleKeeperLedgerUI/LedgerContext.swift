import ChronicleKeeperKit
import SwiftUI

/// What the ledger's views share: the character, the worked-out ledger, and how to change it.
@MainActor
struct LedgerContext {
    let record: CharacterRecord
    let store: CharacterStore
    let ledger: WealthLedger
    let rules: CampaignRules
    /// Where each boon and Chronicle Sheet is used, on every character (R5.10).
    let links: AccessLinkIndex
    /// See `WealthSection.sheetNote`.
    let sheetNote: (SessionProgress) -> AnyView

    init(record: CharacterRecord, store: CharacterStore, sheetNote: @escaping (SessionProgress) -> AnyView) {
        self.record = record
        self.store = store
        self.sheetNote = sheetNote
        ledger = WealthLedger(record: record)
        rules = CampaignRules(campaign: record.campaign)
        links = store.accessLinks
    }

    var currency: Currency { ledger.currency }
    var wealth: CharacterWealth { record.settings.wealth }

    func format(_ copper: Int) -> String {
        Money.format(copper, in: currency)
    }

    /// "+5 sp" for money coming in, "−1 gp" for money going out.
    func formatChange(_ copper: Int) -> String {
        (copper > 0 ? "+" : "") + format(copper)
    }

    func change(_ edit: (inout CharacterWealth, LedgerOrder) -> Void) {
        store.update(record.id) { edit(&$0.wealth, ledger.order) }
    }

    /// Where a purchase or sale can go: starting gold and every adventure, oldest first; with `from`, only from that
    /// key on.
    func destinations(from key: String? = nil) -> [LedgerGroup] {
        ledger.groups.filter { group in
            group.place != .unlisted && !group.isLocked
                && key.map { ledger.order.position(of: group.id) >= ledger.order.position(of: $0) } ?? true
        }
    }
}
