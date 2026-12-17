import Foundation

/// The short names players write factions by: Pathfinder Society (2nd Edition)'s EA, GA, HH, RO, VS and VW, the same
/// two-letter style for Pathfinder's first edition, and for Starfinder Society the codes paizo.com's session reporting
/// form uses (ACQ, DAT, SS-JA). Fame, Total Reputation and Prestige keep their names.
public enum FactionAbbreviation {
    /// The short name by normalized faction name (lowercase letters and digits only, as in `FactionArt`). Spelled out
    /// where plain initials would clash in one campaign (Silver Crusade and Sovereign Court).
    private static let known: [String: String] = [
        // Pathfinder Society (2nd Edition)
        "envoysalliance": "EA", "grandarchive": "GA", "horizonhunters": "HH",
        "radiantoath": "RO", "verdantwheel": "VW", "vigilantseal": "VS",
        // Pathfinder Society (first edition)
        "darkarchive": "DA", "exchange": "EX", "theexchange": "EX", "grandlodge": "GL", "libertysedge": "LE",
        "scarabsages": "SS", "silvercrusade": "SC", "sovereigncourt": "SV", "sczarni": "SZ",
        "shadowlodge": "SL", "lanternlodge": "LL",
        // Starfinder Society (first edition), as paizo.com's session reporting form lists them. Second Seekers
        // has one per leader; "Second Seekers (Ehu)" is how chronicles shorten Ehu Hadif.
        "acquisitives": "ACQ", "advocates": "ADV", "cognates": "COG", "dataphiles": "DAT", "exoguardians": "EXO",
        "manifoldhost": "MH", "wayfinders": "WAY", "secondseekers": "SS",
        "secondseekersehuhadif": "SS-E", "secondseekersehu": "SS-E", "secondseekersjadnura": "SS-JA",
        "secondseekersluwazielsebo": "SS-LE", "secondseekersroheas": "SS(R)", "secondseekerssarmak": "SS-SAR"
    ]

    /// The abbreviation for a faction as paizo.com writes it. A faction not in the list gets the first letters of
    /// its first two words; a one-word name is kept whole.
    public static func of(_ faction: String) -> String {
        let key = String(faction.lowercased().filter { $0.isLetter || $0.isNumber })
        if let known = known[key] { return known }
        // An apostrophe stays inside its word, so an unknown "Seeker's Lodge" reads "SL", not "SS".
        let words = faction.filter { $0 != "'" && $0 != "’" }.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        guard words.count > 1 else { return faction }
        return String(words.prefix(2).compactMap(\.first)).uppercased()
    }

    /// One line for a folded reputation section: "EA 12 · GA 4 · Fame 56": the factions abbreviated, then the
    /// standing (Fame, Total Reputation, Prestige) by its own name.
    public static func summary(of character: CharacterSummary) -> String {
        let factions = character.factions.map { "\(of($0.name)) \($0.value)" }
        let standing = character.standing.map { "\($0.name) \($0.value)" }
        return (factions + standing).joined(separator: " · ")
    }
}
