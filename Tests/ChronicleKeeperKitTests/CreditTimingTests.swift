import Foundation
import KeptFields
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// When a credit given to a 1st-level character below its adventure's range applies (R2.13): a pregen's Chronicle
/// at once unless the player holds it, GM credit held unless the player applies it at once.
struct CreditTimingTests {
    private let pathfinder = ProgressCalculator(campaign: .pathfinder2)

    private func adventure(_ day: Int, levels: String, isGameMaster: Bool = false) -> PlayedSession {
        SessionFactory.session(
            title: "#6-\(10 + day): A Scenario",
            summary: "A Pathfinder Society Scenario designed for \(levels) characters",
            points: SessionPoints(achievementPoints: 4, gmCredits: isGameMaster ? 1 : 0, campaign: .pathfinder2),
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day)
    }

    private func gmCredit(_ day: Int = 1) -> PlayedSession {
        adventure(day, levels: "3rd- through 6th-level", isGameMaster: true)
    }

    private func progress(_ session: PlayedSession, in history: [SessionProgress]) throws -> SessionProgress {
        try #require(history.first { $0.session.id == session.id })
    }

    @Test func gmCreditForAFirstLevelCharacterIsHeldByDefault() throws {
        let credit = gmCredit()
        let held = try progress(credit, in: pathfinder.history(of: [credit], settings: CharacterSettings()))
        #expect(held.creditTiming == .held)
        #expect(held.wasHeld && held.waitsForLevel == 3 && held.totalXP == 0)
        #expect(held.goldLevel == 3)
    }

    @Test func gmCreditAppliedAtOnceCountsNowWithFirstLevelGold() throws {
        let credit = gmCredit()
        var settings = CharacterSettings()
        settings.wealth.setCreditTiming(.atOnce, of: credit.keyWithinCharacter)
        let applied = try progress(credit, in: pathfinder.history(of: [credit], settings: settings))
        #expect(applied.creditTiming == .atOnce)
        #expect(!applied.wasHeld && applied.waitsForLevel == nil)
        #expect(applied.levelWhenPlayed == 1 && applied.goldLevel == 1 && applied.totalXP == 4)
    }

    @Test func aPregenGivenToAFirstLevelCharacterCanBeHeld() throws {
        let pregen = adventure(1, levels: "3rd- through 6th-level")
        var settings = CharacterSettings()
        settings.wealth.pregenLevels[pregen.keyWithinCharacter] = 5
        let atOnce = try progress(pregen, in: pathfinder.history(of: [pregen], settings: settings))
        #expect(atOnce.creditTiming == .atOnce && !atOnce.wasHeld)
        settings.wealth.setCreditTiming(.held, of: pregen.keyWithinCharacter)
        let held = try progress(pregen, in: pathfinder.history(of: [pregen], settings: settings))
        #expect(held.creditTiming == .held && held.waitsForLevel == 5)
    }

    /// Applied at once, the GM credit's XP takes the character to level 2 sooner, which releases a Chronicle held
    /// for level 2 that would otherwise still wait.
    @Test func applyingOneAtOnceReleasesAnotherHeldCreditSooner() throws {
        let credit = gmCredit(1)
        let waiting = adventure(2, levels: "2nd- through 5th-level")
        let played = adventure(3, levels: "1st- through 4th-level")
        var settings = CharacterSettings()
        settings.overrides[played.keyWithinCharacter] = SessionOverride(xp: 8)
        let sessions = [credit, waiting, played]
        #expect(try progress(waiting, in: pathfinder.history(of: sessions, settings: settings)).waitsForLevel == 2)
        settings.wealth.setCreditTiming(.atOnce, of: credit.keyWithinCharacter)
        let history = pathfinder.history(of: sessions, settings: settings)
        let released = try progress(waiting, in: history)
        let afterPlayed = try progress(played, in: history).applyOrder
        #expect(released.waitsForLevel == nil && released.applyOrder > afterPlayed)
        #expect(released.totalXP == 16)
    }

    @Test func aChoiceThatDoesntQualifyCountsAsNoneAndStaysInTheFile() throws {
        let played = adventure(1, levels: "3rd- through 6th-level")
        var settings = CharacterSettings()
        settings.wealth.setCreditTiming(.atOnce, of: played.keyWithinCharacter)
        let held = try progress(played, in: pathfinder.history(of: [played], settings: settings))
        #expect(held.wasHeld && held.waitsForLevel == 3)
        let firstEdition = ProgressCalculator(campaign: .pathfinder1)
        #expect(!firstEdition.isPregenCredit(gmCredit()))
        #expect(settings.wealth.creditTimings[played.keyWithinCharacter] == "atOnce")
    }

    @Test func aValueALaterVersionAddsReadsAsNoChoiceAndIsKept() throws {
        let json = Data(#"{"earned":{},"purchases":{},"creditTimings":{"a":"later","b":"atOnce"}}"#.utf8)
        let wealth = try JSONDecoder().decode(CharacterWealth.self, from: json)
        #expect(wealth.creditTiming(of: "a") == nil && wealth.creditTiming(of: "b") == .atOnce)
        let written = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(written.creditTimings == ["a": "later", "b": "atOnce"])
    }

    @Test func aChoiceEqualToTheDefaultIsKept() throws {
        var wealth = CharacterWealth()
        wealth.setCreditTiming(.held, of: "gm")
        let written = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(written.creditTimings == ["gm": "held"])
    }

    @Test func choicesMergePerSessionAndABackToHoldSurvives() {
        var ancestor = CharacterWealth()
        ancestor.setCreditTiming(.atOnce, of: "a")
        var local = ancestor
        local.setCreditTiming(.held, of: "a")
        var remote = ancestor
        remote.setCreditTiming(.atOnce, of: "b")
        let merged = WealthMerge.merge(local: local, remote: remote, ancestor: ancestor)
        #expect(merged.creditTimings == ["a": "held", "b": "atOnce"])
    }

    @Test func aMovedSessionTakesItsChoiceAlong() throws {
        var settings = CharacterSettings()
        settings.wealth.setCreditTiming(.atOnce, of: "1234#7")
        #expect(settings.reportedSessionKeys == ["1234#7"])
        let taken = settings.takeSession("1234#7")
        let transfer = try #require(taken)
        let session = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.file(transfer, under: session)
        #expect(settings.wealth.creditTimings == [session.keyWithinCharacter: "atOnce"])
    }

    /// A device on 1.4.0 rewrites the ledger without knowing the field: it keeps it as an unknown field, so the
    /// choice comes back whole and a merge doesn't read it as removed.
    @Test func aDeviceOnTheReleasedVersionKeepsTheChoice() throws {
        var ancestor = CharacterWealth()
        ancestor.setCreditTiming(.atOnce, of: "gm")
        var olderDevice = try ReleasedLedger.rewrite(ancestor)
        olderDevice.earned["day"] = 300
        let merged = WealthMerge.merge(local: ancestor, remote: olderDevice, ancestor: ancestor)
        #expect(merged.creditTiming(of: "gm") == .atOnce && merged.earned["day"] == 300)
    }
}

/// The ledger as 1.4.0 read and wrote it: five fields it knows, the rest kept as unknown fields.
private struct ReleasedLedger: Codable {
    private enum CodingKeys: String, CodingKey, CaseIterable {
        case startingFunds, earned, purchases, sheetReadings, replays
    }

    var known: [String: JSONValue] = [:]
    var unknownFields = UnknownFields()

    /// Reads a ledger the way 1.4.0 did and writes it back, then reads it with today's code.
    static func rewrite(_ wealth: CharacterWealth) throws -> CharacterWealth {
        let released = try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(wealth))
        return try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(released))
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        for key in CodingKeys.allCases {
            known[key.stringValue] = try values.decodeIfPresent(JSONValue.self, forKey: key)
        }
        unknownFields = try UnknownFields(from: decoder, known: Set(CodingKeys.allCases.map(\.stringValue)))
    }

    func encode(to encoder: Encoder) throws {
        try unknownFields.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        for key in CodingKeys.allCases { try values.encodeIfPresent(known[key.stringValue], forKey: key) }
    }
}
