import Foundation
import SwiftSoup
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// #40: a first-edition Pathfinder Society player's session, shaped as paizo.com showed one on 2026-12-07: 13 cells
/// and an empty Points cell. 1.2.0 skipped such rows and stopped with "Paizo's website has changed". The names and
/// numbers are made up.
struct FirstEditionSessionTests {
    @Test func readsAFirstEditionPlayersSession() throws {
        let page = try SessionsPageParser.page(from: Self.pageStartingWithAFirstEditionSession())
        #expect(page.sessions.count == 50)
        let session = try #require(page.sessions.first)
        #expect(session.characterNumber == "123456-1")
        #expect(session.characterName == "Coop Tester")
        #expect(session.adventure.title == "#13: The Prince of Augustana")
        #expect(session.sessionNumber == 9)
        #expect(session.faction == "The Concordance")
        #expect(session.points.achievementPoints == 0)
        #expect(!session.isGameMaster)
    }

    @Test func theSessionCountsForItsCharacter() throws {
        let session = try #require(try SessionsPageParser.page(from: Self.pageStartingWithAFirstEditionSession())
            .sessions.first)
        let summary = CharacterSummary(
            number: "123456-1", campaign: .pathfinder1, name: "Coop Tester", factions: [], standing: [])
        let roster = CharacterRoster(summaries: [summary], sessions: [session])
        let record = try #require(roster.characters.first)
        #expect(roster.unmatchedSessions.isEmpty)
        #expect(record.sessions.count == 1)
        #expect(record.level.xp == 1)
    }

    /// The first page of the Sessions tab, its first session row replaced by a first-edition player's session.
    private static func pageStartingWithAFirstEditionSession() throws -> String {
        let document = try SwiftSoup.parse(Fixture.text("sessions-page1"))
        let row = try #require(try document.select("tr").array().first {
            $0.children().array().filter { $0.tagName() == "td" }.count == 13
        })
        try row.html(firstEditionPlayerCells)
        return try document.html()
    }

    private static let firstEditionPlayerCells = """
        <td class="tiny"><time datetime="2026-12-07T08:00:00Z">Today</time></td>
        <td class="tiny"><a href="https://paizo.com/people/GameMaster">Game Master 1</a></td>
        <td class="tiny"><a href="https://paizo.com/products/btpy1abc" title="A Pathfinder Society Scenario">\
        #13: The Prince of Augustana</a></td>
        <td align="center" class="tiny">
        </td>
        <td class="tiny"> 0009999 </td>
        <td class="tiny"><a href="https://paizo.com/events/evt9999">Sample Event 9</a></td>
        <td class="tiny"><a href="/editSession?sessionNumber=9">9</a></td>
        <td class="tiny"> 123456-1 </td>
        <td class="tiny"><a href="https://paizo.com/people/Coop">Coop Tester</a></td>
        <td class="tiny"> The Concordance </td>
        <td class="tiny"> — </td>
        <td class="tiny"></td>
        <td class="tiny"><a href="/editSession?sessionNumber=9">Edit</a></td>
        """
}
