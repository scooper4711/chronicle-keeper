import Foundation
import Testing
@testable import ChronicleKeeperKit

@Suite("Faction abbreviations")
struct FactionAbbreviationTests {
    @Test(arguments: [
        ("Envoy's Alliance", "EA"), ("Grand Archive", "GA"), ("Horizon Hunters", "HH"),
        ("Radiant Oath", "RO"), ("Verdant Wheel", "VW"), ("Vigilant Seal", "VS")
    ])
    func abbreviatesSecondEditionFactions(name: String, expected: String) {
        #expect(FactionAbbreviation.of(name) == expected)
    }

    @Test func keepsSilverCrusadeAndSovereignCourtApart() {
        #expect(FactionAbbreviation.of("Silver Crusade") == "SC")
        #expect(FactionAbbreviation.of("Sovereign Court") == "SV")
    }

    @Test func readsTheNameHoweverPaizoSpellsIt() {
        #expect(FactionAbbreviation.of("The Exchange") == "EX")
        #expect(FactionAbbreviation.of("Exchange") == "EX")
        #expect(FactionAbbreviation.of("Exo-Guardians") == "EG")
        #expect(FactionAbbreviation.of("ENVOYS ALLIANCE") == "EA")
    }

    @Test func unknownFactionsGetTheInitialsOfTheirFirstTwoWords() {
        #expect(FactionAbbreviation.of("Manifold Host of Stars") == "MH")
        #expect(FactionAbbreviation.of("Prestige") == "Prestige")
        #expect(FactionAbbreviation.of("") == "")
        #expect(FactionAbbreviation.of("Seeker's Lodge") == "SL")
        #expect(FactionAbbreviation.of("Seeker’s Lodge") == "SL")
    }

    @Test func summarizesFactionsThenStanding() {
        let character = CharacterSummary(
            number: "123456-2001", campaign: .pathfinder2, name: "A. Player",
            factions: [NamedValue(name: "Envoy's Alliance", value: 12), NamedValue(name: "Grand Archive", value: 4)],
            standing: [NamedValue(name: "Fame", value: 56), NamedValue(name: "Total Reputation", value: 16)])
        #expect(FactionAbbreviation.summary(of: character) == "EA 12 · GA 4 · Fame 56 · Total Reputation 16")
    }

    @Test func summarizesNothingAsAnEmptyLine() {
        let character = CharacterSummary(
            number: "123456-2001", campaign: .pathfinder2, name: "A. Player", factions: [], standing: [])
        #expect(FactionAbbreviation.summary(of: character).isEmpty)
    }
}
