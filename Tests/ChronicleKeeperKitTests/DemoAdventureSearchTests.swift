import Testing
@testable import ChronicleKeeperDemo
@testable import ChronicleKeeperKit

struct DemoAdventureSearchTests {
    @Test func theDemoSearchesItsOwnAdventuresOffline() async throws {
        let search = DemoAdventureSearch()
        let clockmaker = try await search.adventures(matching: "clockmaker", in: [.pathfinder2, .starfinder2])
        let starfinder = try await search.adventures(matching: "1-0", in: [.starfinder2])
        #expect(clockmaker.adventures.map(\.title) == ["#6-14: The Clockmaker's Debt"])
        #expect(clockmaker.isComplete)
        #expect(starfinder.adventures.map(\.code) == ["1-03", "1-09"])
        #expect(try await search.adventures(matching: " ", in: [.pathfinder2]) == .none)
    }

    @Test func theDemosCharactersHavePlayedSomeOfThemButNotAll() throws {
        let played = DemoAccount.snapshot().sessions
        let entries = DemoAdventureSearch.published.map(AdventureEntry.init(published:))
        #expect(entries.contains { entry in played.contains(where: entry.matches) })
        #expect(entries.contains { entry in !played.contains(where: entry.matches) })
        #expect(entries.contains { $0.isRepeatable })
    }
}
