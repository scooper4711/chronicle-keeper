import ChronicleKeeperKit
import Foundation
import SwiftSoup

/// Reads the characters from the Summary tab of My Organized Play.
public enum SummaryPageParser {
    public static func characters(in html: String) throws -> [CharacterSummary] {
        let document = try parseDocument(html, operation: "Reading the Summary page")
        return try document.select("tr").array().compactMap(character(in:))
    }

    /// The "Download Your Venture-Captain Card" button, or nil when the page has none. A button whose text doesn't
    /// read that way is still the card's: the address is what counts.
    public static func cardLink(in html: String, base: URL) throws -> OrganizedPlayCardLink? {
        let document = try parseDocument(html, operation: "Reading the Summary page")
        guard let link = try document.select("a[href*=downloadOrgPlayCard]").first(),
              let url = URL(string: try link.attr("href"), relativeTo: base)?.absoluteURL else { return nil }
        return OrganizedPlayCardLink(title: cardTitle(try link.text()), downloadURL: url)
    }

    /// "Venture-Captain" of "Download Your Venture-Captain Card".
    private static func cardTitle(_ text: String) -> String {
        guard let match = text.firstMatch(of: /^Download Your\s+(.+?)\s+Card$/) else { return "Organized Play" }
        return String(match.1)
    }

    private static func character(in row: Element) throws -> CharacterSummary? {
        let cells = row.children().array().filter { $0.tagName() == "td" }
        guard cells.count >= 4 else { return nil }
        let numberText = try cells[0].text()
        guard let match = numberText.firstMatch(of: /^#\s*(\d+-\d+)$/) else { return nil }
        let (factions, standing) = try values(in: cells[3])
        return CharacterSummary(
            number: String(match.1),
            campaign: Campaign(code: try cells[1].text()),
            name: try cells[2].text(),
            factions: factions,
            standing: standing
        )
    }

    /// "Horizon Hunters: 68", "Fame: 89", each in its own `nobr`.
    private static func values(in cell: Element) throws -> ([NamedValue], [NamedValue]) {
        let pairs = try cell.select("nobr").array().compactMap { namedValue(try $0.text()) }
        let standing = pairs.filter { standingNames.contains($0.name) }
        return (pairs.filter { !standingNames.contains($0.name) }, standing)
    }

    private static func namedValue(_ text: String) -> NamedValue? {
        guard let match = text.firstMatch(of: /^(.+?):\s*(-?\d[\d,]*)$/) else { return nil }
        return NamedValue(name: String(match.1), value: PageNumber.value(match.2) ?? 0)
    }

    private static let standingNames: Set<String> = ["Fame", "Total Reputation", "Prestige", "Total Prestige"]
}

func parseDocument(_ html: String, operation: String) throws -> Document {
    do {
        return try SwiftSoup.parse(html)
    } catch {
        throw ParsingError(operation: operation, reason: "the HTML could not be read (\(error))")
    }
}
