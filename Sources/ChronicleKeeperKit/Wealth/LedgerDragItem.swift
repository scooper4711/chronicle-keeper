/// What a dragged purchase or sale line of the ledger carries: "purchase:<id>" or "sale:<id>" (R5.5).
public struct LedgerDragItem: Equatable, Sendable {
    public enum Kind: String, Sendable { case purchase, sale }

    public let kind: Kind
    public let purchaseID: String

    public init(kind: Kind, purchaseID: String) {
        self.kind = kind
        self.purchaseID = purchaseID
    }

    /// Nil for text that isn't one of the ledger's lines, since any text can be dropped on it.
    public init?(_ text: String) {
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2, let kind = Kind(rawValue: parts[0]) else { return nil }
        self.init(kind: kind, purchaseID: parts[1])
    }

    public var text: String { "\(kind.rawValue):\(purchaseID)" }
}
