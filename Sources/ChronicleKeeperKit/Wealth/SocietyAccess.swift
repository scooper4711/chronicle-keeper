import Foundation

/// The uncommon and rare items every Pathfinder Society (second edition) character has Access to (R5.7): those whose
/// printed Access is membership in the Society, and those Paizo's Character Options page opens to all characters.
/// Buying one needs no boon, so its rarity isn't marked. Aeon stones are among them only as the Pathfinder Society
/// Guide prints them; the Core Rulebook's and GM Core's still need Access. The items are in `table`.
public enum SocietyAccess {
    /// Whether a character of this campaign may buy the purchase's item without a boon for its rarity. An item from
    /// the item data is known by its ID; one typed by hand, by its name.
    public static func isOpen(_ purchase: Purchase, in campaign: Campaign) -> Bool {
        guard campaign == .pathfinder2 else { return false }
        if purchase.itemID.isEmpty { return names.contains(key(purchase.name)) }
        return itemIDs.contains(purchase.itemID)
    }

    static let itemIDs = Set(table.flatMap(\.ids))

    static let names = Set(table.map { key($0.name) })

    /// A name as it is compared: without case, curly apostrophes or doubled spaces.
    static func key(_ name: String) -> String {
        name.lowercased().replacingOccurrences(of: "’", with: "'")
            .split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
    }
}
