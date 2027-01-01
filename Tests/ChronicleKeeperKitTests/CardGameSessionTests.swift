import Foundation
import TablesideAccounts
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

private func html(_ text: String) -> HTTPResponse { HTTPResponse(data: Data(text.utf8)) }

/// paizo.com draws an Adventure Card Society session in 12 cells, without the Reputation column. The app doesn't
/// keep them, but the page's total counts them (#205). The rows here are made up.
struct CardGameSessionTests {
    @Test func skipsACardGameRowAndCountsIt() throws {
        let page = try SessionsPageParser.page(from: Self.page(with: Self.cardGameRow()))
        #expect(page.sessions.isEmpty)
        #expect(page.cardGameRows == 1)
    }

    /// The card game was the Adventure Card Guild before it was the Society.
    @Test func countsAnAdventureCardGuildRow() throws {
        let row = Self.cardGameRow(adventure: "ACG #9-9—A Made-Up Voyage - 9-9A: An Invented Shore")
        let page = try SessionsPageParser.page(from: Self.page(with: row))
        #expect(page.sessions.isEmpty)
        #expect(page.cardGameRows == 1)
    }

    /// Some of the card game's titles name only a code, or the Adventure Path's box (Stephen's list from the
    /// event reporter). The titles here are made up in those shapes.
    @Test(arguments: [
        "9-9A: A Made-Up Gamble",
        "9-9: An Invented Night",
        "Curse of the Crimson Throne 9Z: A Made-Up Ending"
    ])
    func countsACardGameTitleOfOtherShapes(adventure: String) throws {
        let page = try SessionsPageParser.page(from: Self.page(with: Self.cardGameRow(adventure: adventure)))
        #expect(page.cardGameRows == 1)
    }

    @Test func doesNotCountATwelveCellRowOfAnotherKind() throws {
        let row = Self.cardGameRow(adventure: "Pathfinder Society Scenario #9-99: A Made-Up Mission")
        let page = try SessionsPageParser.page(from: Self.page(with: row))
        #expect(page.sessions.isEmpty)
        #expect(page.cardGameRows == 0)
    }

    @Test func refreshesAnAccountWithCardGameSessions() async throws {
        let stub = try Self.stub(lastPageRow: Self.cardGameRow())
        let snapshot = try await OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore())
            .fetchAccount()
        #expect(snapshot.sessions.count == 77)
    }

    @Test func stillStopsWhenAnUnknownRowIsMissingFromTheTotal() async throws {
        let row = Self.cardGameRow(adventure: "Something paizo.com hasn't drawn before")
        let stub = try Self.stub(lastPageRow: row)
        let client = OrganizedPlayClient(http: stub, credentials: InMemoryCredentialStore())
        await #expect(throws: OrganizedPlayError.incompletePaging(read: 77, total: 78)) {
            try await client.fetchAccount()
        }
    }

    /// The account's 77 sessions plus one row on the last page, with both pages' totals saying 78.
    private static func stub(lastPageRow row: String) throws -> StubHTTPClient {
        let stub = try OrganizedPlayClientTests().signedInStub()
        let page1 = try raisingTheTotal(Fixture.text("sessions-page1"))
        let page2 = try raisingTheTotal(Fixture.text("sessions-page2-ajax"))
            .replacing("</table>", with: row + "</table>", maxReplacements: 1)
        stub.on("myAccount/allsessions") { html(page1) }
        stub.on("/ajax/") { html(page2) }
        return stub
    }

    private static func raisingTheTotal(_ page: String) -> String {
        page.replacing(/of(\s+)77/) { "of\($0.1)78" }.replacing(/to(\s+)77/) { "to\($0.1)78" }
    }

    private static func page(with row: String) -> String {
        "<html><body><p>1 to 1 of 1</p><table>\(row)</table></body></html>"
    }

    private static func cardGameRow(
        adventure: String = "PACS Standalone Adventure #1: A Made-Up Voyage"
    ) -> String {
        let cells = [
            "<time>2026-01-02</time>", "", adventure, "", "12345", "A Made-Up Game Day", "1",
            "123456-2001 A. Player", "&mdash;", "", "", "Edit"
        ]
        return "<tr>" + cells.map { "<td>\($0)</td>" }.joined() + "</tr>"
    }
}
