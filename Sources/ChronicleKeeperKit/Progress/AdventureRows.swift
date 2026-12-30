/// How the adventures section shows its sessions: five columns side by side, two lines for each session, or
/// each fact of a session under the one before it, for the accessibility text sizes (#225).
public enum AdventureRows: Sendable {
    case columns, twoLines, stacked

    /// The narrowest section the columns fit in, in points, its edges included. Below it, the date, level, track and
    /// progress leave so little that a badge takes the adventure's title's place (#191). It stays under the width the
    /// section has beside the ledger on a two-column page (R12.10).
    static let narrowestColumns = 560.0

    /// `width` is the room the section is given, or nil before that is known.
    public static func fitting(width: Double?, isCompactDevice: Bool) -> AdventureRows {
        if isCompactDevice { return .twoLines }
        guard let width else { return .columns }
        return width < narrowestColumns ? .twoLines : .columns
    }
}
