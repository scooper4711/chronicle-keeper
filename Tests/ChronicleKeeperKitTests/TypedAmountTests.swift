import ChronicleKeeperAccount
import ChronicleKeeperKit
@testable import ChronicleKeeperLedgerUI
import Foundation
import SwiftUI
import Testing

/// What a money field keeps when the app leaves the foreground in the middle of typing.
struct TypedAmountTests {
    @Test func aTypedAmountIsKeptAndItsTextStays() {
        var typed = Self.field(showing: nil, thenTyped: "7")
        #expect(typed.amountToKeep(over: nil, in: .gold) == 700)
        #expect(typed.text == "7")
    }

    @Test func whatIsKeptIsKeptOnlyOnce() {
        var typed = Self.field(showing: 1400, thenTyped: "7")
        #expect(typed.amountToKeep(over: 1400, in: .gold) == 700)
        #expect(!typed.isEdited)
        #expect(typed.amountToKeep(over: 700, in: .gold) == nil)
    }

    @Test func typingCanGoOnAfterwards() {
        var typed = Self.field(showing: 1400, thenTyped: "7")
        _ = typed.amountToKeep(over: 1400, in: .gold)
        typed.text = "75"
        #expect(typed.amountToKeep(over: 700, in: .gold) == 7500)
    }

    /// The cursor alone, in a field that another device changes meanwhile, must not bring the old amount back.
    @Test func anUntouchedFieldKeepsNothing() {
        var typed = TypedAmount()
        typed.show(1400, in: .gold)
        #expect(!typed.isEdited)
        #expect(typed.amountToKeep(over: 2000, in: .gold) == nil)
    }

    @Test func aHalfTypedAmountDoesNotReplaceOneThatArrivedMeanwhile() {
        var typed = Self.field(showing: 1400, thenTyped: "7")
        #expect(typed.amountToKeep(over: 2000, in: .gold) == nil)
    }

    @Test(arguments: ["", "  ", "seven"])
    func textThatIsNoAmountKeepsTheSavedOne(text: String) {
        var typed = Self.field(showing: 1400, thenTyped: text)
        #expect(typed.amountToKeep(over: 1400, in: .gold) == nil)
    }

    @Test func theSameAmountInOtherWordsIsNoChange() {
        var typed = Self.field(showing: 1400, thenTyped: "14")
        #expect(typed.amountToKeep(over: 1400, in: .gold) == nil)
    }

    /// The way an amount takes when the Mac app quits: a new start reads it from the file, though nothing waited.
    @MainActor
    @Test func anAmountKeptAtQuittingIsThereAtTheNextStart() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("typed-amount-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileCharacterRepository(folder: folder).saveSnapshot(SnapshotFactory.snapshot())
        let store = Self.start(in: folder)
        let record = try #require(store.roster.characters.first)
        let context = LedgerContext(record: record, store: store) { _ in AnyView(EmptyView()) }

        var typed = Self.field(showing: nil, thenTyped: "10")
        typed.keep(over: nil, in: .gold) { amount in context.change { wealth, _ in wealth.earnedIncome["a"] = amount } }

        #expect(Self.start(in: folder).allSettings[record.id]?.wealth.earnedIncome == ["a": 1000])
    }

    @MainActor
    private static func start(in folder: URL) -> CharacterStore {
        let store = CharacterStore(repository: FileCharacterRepository(folder: folder)) { SnapshotFactory.snapshot() }
        store.load()
        return store
    }

    private static func field(showing amount: Int?, thenTyped text: String) -> TypedAmount {
        var typed = TypedAmount()
        typed.show(amount, in: .gold)
        typed.text = text
        return typed
    }
}
