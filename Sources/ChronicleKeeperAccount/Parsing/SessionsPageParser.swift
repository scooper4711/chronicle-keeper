import ChronicleKeeperKit
import Foundation
import SwiftSoup

/// "51 to 77 of 77": the rows a Sessions page shows.
public struct PageRange: Hashable, Sendable {
    public let first: Int
    public let last: Int
    public let total: Int

    public var isLastPage: Bool { last >= total }
}

/// A number as paizo.com's pages write it, with commas between the thousands ("1,234", #171).
enum PageNumber {
    static func value(_ text: Substring) -> Int? {
        Int(text.replacing(",", with: ""))
    }
}

/// One page of the Sessions tab, or the Ajax fragment that replaces it.
public struct SessionsPage: Sendable {
    public let sessions: [PlayedSession]
    public let range: PageRange?
    /// The "next >" link, which is session-bound and comes from the page just loaded.
    public let nextPage: AjaxLink?
    /// Adventure Card Society sessions on the page, which the app doesn't keep but the page's total counts (#205).
    public let cardGameRows: Int
}

/// Reads the Sessions tab of My Organized Play.
public enum SessionsPageParser {
    public static func page(from html: String) throws -> SessionsPage {
        let document = try parseDocument(html, operation: "Reading a Sessions page")
        let rows = try document.select("tr").array()
        return SessionsPage(
            sessions: try rows.filter(isSessionRow).map(SessionRowParser.session(in:)),
            range: try range(in: document),
            nextPage: try nextPage(in: document),
            cardGameRows: try rows.filter(isCardGameRow).count
        )
    }

    /// The card game's adventure titles, checked against all 309 in paizo.com's event reporter (Stephen, via Lena):
    /// PACS, ACG for the older Adventure Card Guild, "Adventure Card", a bare code ("4-6A: …", where the other
    /// campaigns write "#4-06"), and "Curse of the Crimson Throne 1D: …". Android's port uses the same rule.
    private static var cardGameTitle: Regex<Substring> {
        /\bPACS\b|\bACG\b|Adventure Card|(?:^|\s)\d+-\d+[A-Z]?:|\bCurse of the Crimson Throne \d+[A-Z]?:/
    }

    /// paizo.com draws an Adventure Card Society session in 12 cells, without the Reputation column. The app
    /// doesn't keep them (Stephen: "We don't support those, so we can just filter them out"). Only a row whose
    /// adventure names the card game counts. A 12-cell row of another kind still trips the total's check (#205).
    private static func isCardGameRow(_ row: Element) throws -> Bool {
        let cells = row.children().array().filter { $0.tagName() == "td" }
        guard cells.count == 12 else { return false }
        return try cells[2].text().contains(cardGameTitle)
    }

    /// Session rows are the table's only rows of 13 cells. Their Points cell isn't checked: a session may earn
    /// nothing, or points the app doesn't know, and is still a session that the page's total counts (#40).
    private static func isSessionRow(_ row: Element) -> Bool {
        row.children().array().filter { $0.tagName() == "td" }.count == 13
    }

    private static func range(in document: Document) throws -> PageRange? {
        let text = try document.text()
        guard let match = text.firstMatch(of: /(\d[\d,]*)\s+to\s+(\d[\d,]*)\s+of\s+(\d[\d,]*)/) else {
            return nil
        }
        return PageRange(
            first: PageNumber.value(match.1) ?? 0,
            last: PageNumber.value(match.2) ?? 0,
            total: PageNumber.value(match.3) ?? 0
        )
    }

    private static func nextPage(in document: Document) throws -> AjaxLink? {
        let links = try document.select("a").array()
        guard let link = try links.first(where: { try $0.text() == "next >" }) else { return nil }
        guard let next = AjaxLink(link) else {
            throw ParsingError(operation: "Reading a Sessions page", reason: "the next-page link has no Ajax target")
        }
        return next
    }
}
