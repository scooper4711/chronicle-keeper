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

    @Test(arguments: [
        ("The Concordance", "TC"), ("Dark Archive", "DA"), ("The Exchange", "EX"), ("Grand Lodge", "GL"),
        ("Liberty's Edge", "LE"), ("Scarab Sages", "SS"), ("Silver Crusade", "SiC"), ("Sovereign Court", "SOV")
    ])
    func abbreviatesFirstEditionFactionsAsPaizoReportsThem(name: String, expected: String) {
        #expect(FactionAbbreviation.of(name) == expected)
    }

    @Test(arguments: [
        ("Acquisitives", "ACQ"), ("Advocates", "ADV"), ("Cognates", "COG"), ("Dataphiles", "DAT"),
        ("Exo-Guardians", "EXO"), ("Manifold Host", "MH"), ("Wayfinders", "WAY"),
        ("Second Seekers (Ehu Hadif)", "SS-E"), ("Second Seekers (Jadnura)", "SS-JA"),
        ("Second Seekers (Luwazi Elsebo)", "SS-LE"), ("Second Seekers (Roheas)", "SS(R)"),
        ("Second Seekers (Sarmak)", "SS-SAR")
    ])
    func abbreviatesStarfinderFactionsAsPaizoReportsThem(name: String, expected: String) {
        #expect(FactionAbbreviation.of(name) == expected)
    }

    @Test func tellsTheSecondSeekersLeadersApart() {
        let character = CharacterSummary(
            number: "123456-701", campaign: .starfinder1, name: "A. Player",
            factions: [NamedValue(name: "Second Seekers (Jadnura)", value: 3),
                       NamedValue(name: "Second Seekers (Roheas)", value: 7)],
            standing: [NamedValue(name: "Fame", value: 10)])
        #expect(FactionAbbreviation.summary(of: character) == "SS-JA 3 · SS(R) 7 · Fame 10")
    }

    @Test func readsTheNameHoweverPaizoSpellsIt() {
        #expect(FactionAbbreviation.of("The Exchange") == "EX")
        #expect(FactionAbbreviation.of("Exchange") == "EX")
        #expect(FactionAbbreviation.of("Exo-Guardians") == "EXO")
        #expect(FactionAbbreviation.of("ENVOYS ALLIANCE") == "EA")
    }

    @Test func unknownFactionsGetTheInitialsOfTheirFirstTwoWords() {
        #expect(FactionAbbreviation.of("Nebula Rangers of Triaxus") == "NR")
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
