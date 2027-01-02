import Foundation
import SwiftSoup
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

struct SessionsPageParserTests {
    @Test func readsTheFirstPage() throws {
        let page = try Fixture.sessionsPage1()
        #expect(page.sessions.count == 50)
        #expect(page.range == PageRange(first: 1, last: 50, total: 77))
        let next = try #require(page.nextPage)
        #expect(next.path.hasPrefix("/cgi-bin/WebObjects/Store.woa/1/ajax/"))
        #expect(next.containerID.hasPrefix("auc_"))
    }

    @Test func readsTheLastPageFromTheAjaxFragment() throws {
        let page = try Fixture.sessionsPage2()
        #expect(page.sessions.count == 27)
        #expect(page.range?.isLastPage == true)
        #expect(page.nextPage == nil)
    }

    @Test func readsAGameMasterRow() throws {
        let session = try #require(try Fixture.sessionsPage1().sessions.first)
        #expect(session.isGameMaster)
        #expect(session.campaign == .starfinder2)
        #expect(session.points.achievementPoints == 8)
        #expect(session.points.gmCredits == 1)
        #expect(session.reputation == 2)
        #expect(session.faction.isEmpty)
        #expect(session.characterNumber == nil)
        #expect(session.sessionNumber == 5)
        #expect(session.adventure.title == "Starfinder Society Scenario #1-10: Rites of Rekindling")
        #expect(session.adventure.productID == "btq0e8yu")
        #expect(session.date == ISO8601DateFormatter().date(from: "2026-11-07T08:00:00Z"))
    }

    @Test func readsAPlayedRow() throws {
        let sessions = try Fixture.sessionsPage1().sessions
        let played = try #require(sessions.first { $0.campaign == .pathfinder2 && !$0.isGameMaster })
        #expect(played.characterNumber?.hasPrefix("123456-20") == true)
        #expect(played.reputation != nil)
        #expect(!played.faction.isEmpty)
        #expect(played.gameMaster.hasPrefix("Game Master"))
    }

    @Test func keepsRowsWithoutADate() throws {
        let sessions = try Fixture.sessionsPage2().sessions
        #expect(sessions.filter { $0.date == nil }.count == 4)
    }

    @Test func everyRowHasACampaignAndAnAdventure() throws {
        let sessions = try Fixture.sessionsPage1().sessions + Fixture.sessionsPage2().sessions
        #expect(sessions.allSatisfy { if case .other = $0.campaign { false } else { true } })
        #expect(sessions.allSatisfy { !$0.adventure.title.isEmpty })
        #expect(Set(sessions.map(\.id)).count == 77)
    }

    @Test(arguments: ["", "—", "2 Fame", "0.00 Adventure Card Guild Points"])
    func readsARowWhosePointsTheAppDoesNotKnow(points: String) throws {
        let html = try Self.firstPage(replacingCell: 3, with: points)
        let page = try SessionsPageParser.page(from: html)
        #expect(page.sessions.count == 50)
        let session = try #require(page.sessions.first)
        #expect(session.points.achievementPoints == 0)
        #expect(session.points.gmCredits == 0)
        #expect(session.adventure.title == "Starfinder Society Scenario #1-10: Rites of Rekindling")
    }

    @Test func rejectsANextLinkWithoutAnAjaxTarget() {
        let html = #"<a href="/next">next &gt;</a>"#
        #expect(throws: ParsingError.self) { try SessionsPageParser.page(from: html) }
    }

    /// paizo.com writes a long session number with commas (#116). Anything else that isn't a number reads as 0.
    @Test(arguments: [("1,234,567", 1_234_567), ("12", 12), ("1.234", 0), ("", 0)])
    func readsASessionNumber(text: String, number: Int) throws {
        let page = try SessionsPageParser.page(from: try Self.firstPage(replacingCell: 6, with: text))
        #expect(try #require(page.sessions.first).sessionNumber == number)
    }

    /// The first page, with one cell of its first session row replaced.
    private static func firstPage(replacingCell index: Int, with text: String) throws -> String {
        let document = try SwiftSoup.parse(Fixture.text("sessions-page1"))
        let row = try #require(try document.select("tr").array().first {
            $0.children().array().filter { $0.tagName() == "td" }.count == 13
        })
        try row.children().array().filter { $0.tagName() == "td" }[index].html(text)
        return try document.html()
    }
}

/// paizo.com writes a thousand sessions as "1,234" (#171).
struct SessionsPageRangeTests {
    @Test func readsATotalWithAThousandsComma() throws {
        let page = try SessionsPageParser.page(from: "<html><body><p>1 to 50 of 1,234</p></body></html>")
        #expect(page.range == PageRange(first: 1, last: 50, total: 1234))
        #expect(page.range?.isLastPage == false)
    }

    @Test func readsTheLastPageOfThousands() throws {
        let page = try SessionsPageParser.page(from: "<html><body><p>1,201 to 1,234 of 1,234</p></body></html>")
        #expect(page.range == PageRange(first: 1201, last: 1234, total: 1234))
        #expect(page.range?.isLastPage == true)
    }

    @Test func plansEveryPageOfThousands() {
        let range = PageRange(first: 1, last: 50, total: 1234)
        #expect(OrganizedPlayClient.pagesAfter(range, maximum: 199) == 24)
    }
}
