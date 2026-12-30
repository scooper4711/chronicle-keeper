import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// An amount in the ledger, right-aligned digits, in red when it is negative: a balance below zero.
struct MoneyText: View {
    let amount: Int
    let context: LedgerContext

    var body: some View {
        LedgerFigure(text: context.format(amount), isNegative: amount < 0)
    }
}

/// What a line changed: "+0.5 gp" for a sale, "−1 gp" in red for a purchase.
struct MoneyChangeText: View {
    let amount: Int
    let context: LedgerContext

    var body: some View {
        LedgerFigure(text: context.formatChange(amount), isNegative: amount < 0)
    }
}

/// A figure as the ledger shows it.
private struct LedgerFigure: View {
    let text: String
    let isNegative: Bool

    var body: some View {
        Text(text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).modifier(FigureInk(isNegative: isNegative))
    }
}

/// The ink of a figure: red when it is negative, else its surroundings' own.
struct FigureInk: ViewModifier {
    let isNegative: Bool

    func body(content: Content) -> some View {
        if isNegative { content.alerting(.red) } else { content }
    }
}

/// A money amount typed by hand. Empty means none (nil); text that doesn't read as money is put back as it was.
/// Saved on Return, when the field loses focus or goes away and, as far as it is typed, when an iPad or iPhone
/// leaves the app or the Mac app quits.
struct MoneyField: View {
    let label: String
    let amount: Int?
    let placeholder: String
    let currency: Currency
    let commit: (Int?) -> Void
    @State private var typed = TypedAmount()
    @FocusState private var isFocused: Bool
    @Environment(\.skin) private var skin
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TextField(label, text: $typed.text, prompt: prompt)
            .labelsHidden()
            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
            .monospacedDigit()
            .modifier(SkinnedField())
            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : LedgerColumn.income)
            .focused($isFocused)
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            // Not on the Mac, where this comes with every look at another window, such as the sheet's PDF.
            .onChange(of: scenePhase) { _, phase in if phase != .active { keep() } }
            #else
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                keep()
            }
            #endif
            .onSubmit(save)
            .onChange(of: isFocused) { _, focused in if !focused { save() } }
            .onChange(of: amount) { _, _ in if !isFocused { typed.show(amount, in: currency) } }
            .onAppear { typed.show(amount, in: currency) }
            // Another character chosen in the sidebar takes the field away without its focus being lost first.
            .onDisappear(perform: save)
            .accessibilityLabel(label)
    }

    /// What could be typed. The system's gray is lost on a painted field.
    private var prompt: Text {
        skin.id == .flat ? Text(placeholder) : Text(placeholder).foregroundStyle(Color.primary.opacity(0.7))
    }

    private func save() {
        guard typed.isEdited else { return typed.show(amount, in: currency) }
        if typed.trimmedText.isEmpty {
            commit(nil)
            return typed.show(nil, in: currency)
        }
        guard let value = Money.parse(typed.trimmedText, in: currency) else {
            return typed.show(amount, in: currency)
        }
        commit(value)
        typed.show(value, in: currency)
    }

    /// Someone can go to the Home Screen in the middle of typing and end the app there, or quit the Mac app.
    private func keep() {
        typed.keep(over: amount, in: currency, commit: commit)
    }
}
