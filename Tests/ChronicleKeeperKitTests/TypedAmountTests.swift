import ChronicleKeeperKit
@testable import ChronicleKeeperLedgerUI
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

    private static func field(showing amount: Int?, thenTyped text: String) -> TypedAmount {
        var typed = TypedAmount()
        typed.show(amount, in: .gold)
        typed.text = text
        return typed
    }
}
