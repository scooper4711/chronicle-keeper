import Foundation
import KeptFields
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Income earned after an adventure and not on its sheet (R5.14): kept with the ledger, one field per adventure.
struct EarnedIncomeTests {
    private typealias Factory = WealthFactory

    private func json(_ wealth: CharacterWealth) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try #require(String(bytes: encoder.encode(wealth), encoding: .utf8))
    }

    // MARK: - Storage

    @Test func aLedgerWithoutIncomeIsSavedAsBefore() throws {
        let wealth = CharacterWealth(earned: [Factory.key(1): 1_400])
        #expect(try json(wealth) == #"{"earned":{"1234#1":1400},"purchases":{}}"#)
    }

    @Test func incomeIsSavedAndReadBack() throws {
        var wealth = CharacterWealth()
        wealth.earnedIncome[Factory.key(2)] = 250
        #expect(try json(wealth).contains(#""earnedIncome":{"1234#2":250}"#))
        let read = try JSONDecoder().decode(CharacterWealth.self, from: JSONEncoder().encode(wealth))
        #expect(read.earnedIncome == [Factory.key(2): 250])
        #expect(read.unknownFields == UnknownFields())
    }

    @Test func aFileWithoutIncomeReadsAsNone() throws {
        let read = try JSONDecoder().decode(CharacterWealth.self, from: Data(#"{"earned":{},"purchases":{}}"#.utf8))
        #expect(read.earnedIncome.isEmpty)
    }

    @Test func incomeTypedOnTwoDevicesBothSurvive() {
        let ancestor = CharacterWealth()
        var local = ancestor
        local.earnedIncome["a"] = 100
        var remote = ancestor
        remote.earnedIncome["b"] = 200
        #expect(WealthMerge.merge(local: local, remote: remote, ancestor: ancestor).earnedIncome
            == ["a": 100, "b": 200])
    }

    // MARK: - The ledger

    @Test func incomeFollowsTheGoldAndCountsInTheBalance() {
        var wealth = CharacterWealth(earned: [Factory.key(1): 1_400])
        wealth.earnedIncome[Factory.key(1)] = 300
        let ledger = WealthLedger(record: Factory.record(sessions: 2, wealth: wealth))
        #expect(ledger.groups[0].lines.map(\.id) == ["start"])
        #expect(ledger.groups[1].lines.map(\.id) == ["earned", "earnedIncome"])
        #expect(ledger.groups[1].lines.map(\.balance) == [2_900, 3_200])
        #expect(ledger.balance == 3_200)
    }

    @Test func anEmptyIncomeFieldCountsAsNothingAndIsntMissingGold() {
        let ledger = WealthLedger(record: Factory.record(sessions: 2))
        #expect(ledger.groups[1].lines[1].entry == .earnedIncome(nil))
        #expect(ledger.groups[1].lines[1].amount == 0)
        #expect(ledger.adventuresWithoutGold == 2)
    }

    @Test func purchasesOfAnAdventureNoLongerListedGetNoIncomeLine() {
        var wealth = CharacterWealth()
        wealth.add(Factory.purchase("rope", price: 400, after: "gone"))
        let unlisted = WealthLedger(record: Factory.record(sessions: 1, wealth: wealth)).groups.last
        #expect(unlisted?.id == "unlisted")
        #expect(unlisted?.lines.map(\.id) == ["purchase-rope"])
    }

    @Test func aRepeatThatDoesntCountGetsNoIncomeLine() {
        let wheels = "#6-08: Upon Wheels and Rime"
        let sessions = [DuplicateFactory.session(wheels, day: 1), DuplicateFactory.session(wheels, day: 2)]
        let groups = WealthLedger(record: DuplicateFactory.record(sessions)).groups
        #expect(groups.map { $0.lines.map(\.id) } == [["start"], ["earned", "earnedIncome"], ["earned"]])
    }

    // MARK: - Moving a session's data

    @Test func incomeFollowsAnUnreportedSheetToItsSession() {
        var settings = UnreportedFactory.settings(["a": UnreportedFactory.reading()])
        settings.wealth.earnedIncome[UnreportedSheet.key("a")] = 500
        let reported = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.adopt(UnreportedSheet.key("a"), as: reported, pendingFile: "")
        #expect(settings.wealth.earnedIncome == [reported.keyWithinCharacter: 500])
    }

    @Test func aMovedSessionTakesItsIncomeAlong() throws {
        var settings = CharacterSettings()
        settings.wealth.earnedIncome["old"] = 500
        let taken = settings.takeSession("old")
        let transfer = try #require(taken)
        #expect(transfer.earnedIncome == 500)
        #expect(settings.wealth.earnedIncome.isEmpty)
        let session = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.file(transfer, under: session)
        #expect(settings.wealth.earnedIncome == [session.keyWithinCharacter: 500])
    }

    @Test func filingKeepsTheSessionsOwnIncome() {
        var settings = CharacterSettings()
        let session = SessionFactory.session(title: "#6-05: Ashes Over Highhelm", sessionNumber: 2)
        settings.wealth.earnedIncome[session.keyWithinCharacter] = 100
        settings.file(SheetTransfer(earnedIncome: 500), under: session)
        #expect(settings.wealth.earnedIncome == [session.keyWithinCharacter: 100])
    }

    /// Without this, a session with only income kept for it would be neither moved nor followed.
    @Test func aSessionWithOnlyIncomeCountsAsKept() {
        var settings = CharacterSettings()
        settings.wealth.earnedIncome["1234#7"] = 500
        #expect(settings.reportedSessionKeys == ["1234#7"])
    }
}
