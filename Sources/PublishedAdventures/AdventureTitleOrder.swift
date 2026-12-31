import Foundation

/// The order of adventures' titles within one campaign: numbers in order ("#6-04" before "#6-10"), whether or not
/// the campaign's code stands before the number. paizo.com writes "SFS2 #1-15: …" beside
/// "Starfinder Society Scenario #1-10: …", which is shown as "#1-10: …" (#179).
public struct AdventureTitleOrder: SortComparator {
    public var order = SortOrder.forward

    public init() { /* Forward, as a list starts. */ }

    public func compare(_ first: String, _ second: String) -> ComparisonResult {
        var comparator = String.StandardComparator.localizedStandard
        comparator.order = order
        return comparator.compare(Self.withoutCampaign(first), Self.withoutCampaign(second))
    }

    /// "#1-15: …" for "SFS2 #1-15: …"; "Special #6-00: …" and "Pathfinder Bounty #9: …" stay whole.
    private static func withoutCampaign(_ title: String) -> String {
        guard let number = title.firstIndex(of: "#"),
              campaignCodes.contains(title[..<number].trimmingCharacters(in: .whitespaces))
        else { return title }
        return String(title[number...])
    }

    /// The codes that `Campaign(code:)` in ChronicleKeeperKit reads.
    private static let campaignCodes: Set<String> = [
        "PFS", "PFS1", "PFS2", "PFS(1ed)", "PFS(2ed)", "SFS", "SFS1", "SFS2", "SFS(1ed)", "SFS(2ed)"
    ]
}
