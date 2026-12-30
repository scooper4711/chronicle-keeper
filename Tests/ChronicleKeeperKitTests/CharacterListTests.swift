import Foundation
import Testing
@testable import ChronicleKeeperKit

@Suite("Sorting and filtering the character list")
struct CharacterListTests {
    private static let day: TimeInterval = 86_400

    /// Three Pathfinder characters and one Starfinder character. Zed is level 5 and played most recently, Amara is
    /// level 3, Bo (number 2010) never played; Vex plays Starfinder.
    private func roster() -> CharacterRoster {
        let summaries = [
            summary("123456-2010", "Bo"), summary("123456-2002", "Zed"), summary("123456-2009", "Amara"),
            summary("123456-701", "Vex", campaign: .starfinder1)
        ]
        let sessions = [
            SessionFactory.session(date: Date(timeIntervalSince1970: 1_780_000_000), characterName: "Zed",
                            playerNumber: "123456-2002"),
            SessionFactory.session(date: Date(timeIntervalSince1970: 1_780_000_000 - 30 * Self.day),
                            characterName: "Amara", playerNumber: "123456-2009")
        ]
        let settings = ["123456-2002": CharacterSettings(startingLevel: 5),
                        "123456-2009": CharacterSettings(startingLevel: 3)]
        return CharacterRoster(summaries: summaries, sessions: sessions, settings: settings)
    }

    private func summary(_ number: String, _ name: String, campaign: Campaign = .pathfinder2) -> CharacterSummary {
        CharacterSummary(number: number, campaign: campaign, name: name, factions: [], standing: [])
    }

    private func names(_ sort: CharacterSort, _ filter: CharacterFilter = CharacterFilter()) -> [[String]] {
        roster().sections(sortedBy: sort, filter: filter).map { $0.characters.map(\.name) }
    }

    @Test func sortsEachGameOnItsOwn() {
        #expect(names(.number) == [["Zed", "Amara", "Bo"], ["Vex"]])
        #expect(names(.name) == [["Amara", "Bo", "Zed"], ["Vex"]])
        #expect(names(.level) == [["Zed", "Amara", "Bo"], ["Vex"]])
        #expect(names(.lastPlayed) == [["Zed", "Amara", "Bo"], ["Vex"]])
    }

    /// The names in the sort menu, and the words the chosen order is saved as.
    @Test func eachOrderHasItsNameAndItsSavedWord() {
        #expect(CharacterSort.allCases.map(\.displayName) == ["Character Number", "Name", "Level", "Last Played"])
        #expect(CharacterSort.allCases.map(\.id) == ["number", "name", "level", "lastPlayed"])
    }

    @Test func aSectionIsItsGames() {
        let sections = roster().sections(sortedBy: .name, filter: CharacterFilter())
        #expect(sections.map(\.id) == [.pathfinder2, .starfinder1])
    }

    @Test func readsCharacterNumbersAsNumbers() {
        // As text "1001" comes before "701".
        let sorted = [record("123456-1001"), record("123456-701")].sorted(by: CharacterSort.number.isBefore)
        #expect(sorted.map(\.id) == ["123456-701", "123456-1001"])
    }

    @Test func breaksTiesByNumber() {
        let sorted = [record("123456-2002", name: "Same"), record("123456-2001", name: "Same")]
            .sorted(by: CharacterSort.name.isBefore)
        #expect(sorted.map(\.id) == ["123456-2001", "123456-2002"])
    }

    @Test func searchesNamesAndNumbers() {
        #expect(names(.name, CharacterFilter(searchText: "  ama ")) == [["Amara"]])
        #expect(names(.name, CharacterFilter(searchText: "-701")) == [["Vex"]])
        #expect(names(.name, CharacterFilter(searchText: "nobody")).isEmpty)
    }

    @Test func hidesAGame() {
        let filter = CharacterFilter(hiddenGames: ["PFS2"])
        #expect(names(.name, filter) == [["Vex"]])
        #expect(filter.isNarrowing)
        #expect(!filter.shows(.pathfinder2) && filter.shows(.starfinder1))
    }

    @Test func keepsALevelRange() {
        let filter = CharacterFilter(levels: LevelRange(lowest: 2, highest: 4))
        #expect(names(.name, filter) == [["Amara"]])
        #expect(filter.isNarrowing)
        #expect(!CharacterFilter(searchText: "Zed").isNarrowing)
    }

    @Test func knowsWhenACharacterLastPlayed() throws {
        let zed = try #require(roster().characters.first { $0.name == "Zed" })
        #expect(zed.lastPlayed == Date(timeIntervalSince1970: 1_780_000_000))
        #expect(try #require(roster().characters.first { $0.name == "Bo" }).lastPlayed == nil)
    }

    @Test func anOpenEndReachesTheFirstOrLastLevel() {
        #expect(LevelEnds().range == nil)
        #expect(LevelEnds(lowest: 5).range == LevelRange(lowest: 5, highest: 20))
        #expect(LevelEnds(highest: 4).range == LevelRange(lowest: 1, highest: 4))
    }

    @Test func anEndChosenPastTheOtherPullsItAlong() {
        var ends = LevelEnds(lowest: 5, highest: 10)
        ends.setLowest(15)
        #expect(ends.range == LevelRange(lowest: 15, highest: 15))
        ends.setHighest(3)
        #expect(ends.range == LevelRange(lowest: 3, highest: 3))
    }

    @Test func anyOnOneEndKeepsTheOther() {
        var ends = LevelEnds(lowest: 5, highest: 10)
        ends.setHighest(0)
        #expect(ends.range == LevelRange(lowest: 5, highest: 20))
        ends.setLowest(0)
        #expect(ends.range == nil)
    }

    private func record(_ number: String, name: String = "A. Player") -> CharacterRecord {
        CharacterRoster(summaries: [summary(number, name)], sessions: []).characters[0]
    }
}
