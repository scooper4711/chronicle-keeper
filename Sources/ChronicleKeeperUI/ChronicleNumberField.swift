import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import ChronicleNumbers
import PaintedSkins
import SwiftUI

/// A session's Chronicle number on its page (#308): the one the player typed or, in gray, the one the app counts.
/// Emptied, the field goes back to counting. It saves when the ledger's amounts do (`MoneyField`).
struct ChronicleNumberField: View {
    let progress: SessionProgress
    let record: CharacterRecord
    let store: CharacterStore
    @State private var text = ""
    /// What the field showed before anybody typed, which says whether there is something to save.
    @State private var shown = ""
    /// Whether the last text was no number a Chronicle can have.
    @State private var isRefused = false
    @FocusState private var isFocused: Bool
    @Environment(\.skin) private var skin
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            field
            if isRefused {
                Text("Type a whole number from \(ChronicleNumbers.allowed.lowerBound) to "
                    + "\(ChronicleNumbers.allowed.upperBound).")
                    .font(.callout).alerting(.red)
                    .accessibilityIdentifier("chronicle-number-refused")
            }
        }
    }

    private var field: some View {
        TextField("Chronicle Number", text: $text, prompt: prompt)
            .labelsHidden()
            .monospacedDigit()
            // Before the painted field: after it, its picture has the name as well.
            .accessibilityLabel("Chronicle number")
            .accessibilityIdentifier("chronicle-number")
            .modifier(SkinnedField())
            .frame(maxWidth: typeSize.isAccessibilitySize ? 200 : 120)
            .focused($isFocused)
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            .onChange(of: scenePhase) { _, phase in if phase != .active { save() } }
            #else
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                save()
            }
            #endif
            .onSubmit(save)
            .onChange(of: isFocused) { _, focused in if !focused { save() } }
            .onChange(of: progress.knownNumber) { _, _ in if !isFocused { show() } }
            .onAppear(perform: show)
            .onDisappear(perform: save)
    }

    /// The counted number. The system's gray is lost on a painted field.
    private var prompt: Text {
        let counted = Text(progress.chronicleNumber.map(String.init) ?? "None")
        return skin.id == .flat ? counted : counted.foregroundStyle(Color.primary.opacity(0.7))
    }

    private func show() {
        shown = progress.knownNumber.map(String.init) ?? ""
        text = shown
    }

    private func save() {
        let typed = text.trimmingCharacters(in: .whitespaces)
        // Nothing typed: another device may have changed the number while the cursor was here.
        guard typed != shown else { return show() }
        let number = Int(typed).flatMap { ChronicleNumbers.allowed.contains($0) ? $0 : nil }
        isRefused = number == nil && !typed.isEmpty
        if isRefused { return show() }
        let key = progress.session.keyWithinCharacter
        store.update(record.id) { $0.wealth.chronicleNumbers[key] = number }
        shown = number.map(String.init) ?? ""
        text = shown
    }
}

/// What the app says about a Chronicle's number.
enum ChronicleNumberText {
    /// "Chronicle 7" in the small line under an adventure's title, where there is no column for it.
    static func short(_ progress: SessionProgress) -> String? {
        progress.chronicleNumber.map { "Chronicle \($0)" }
    }

    /// Where the number comes from, which other Chronicles have it, and what it did to the order.
    static func note(_ progress: SessionProgress, in record: CharacterRecord) -> String {
        [source(progress), order(progress), others(with: progress, in: record)]
            .compactMap { $0 }.joined(separator: " ")
    }

    private static func source(_ progress: SessionProgress) -> String? {
        guard progress.knownNumber == nil else { return nil }
        return progress.chronicleNumber == nil
            ? "A session that doesn't count has no Chronicle of its own."
            : "Counted by the app. If your Chronicle has another number, type it here."
    }

    private static func order(_ progress: SessionProgress) -> String? {
        progress.countedAfterNumber.map { "Counted after Chronicle \($0) of the same day, because of their numbers." }
    }

    private static func others(with progress: SessionProgress, in record: CharacterRecord) -> String? {
        guard let number = progress.chronicleNumber else { return nil }
        let names = record.sessions.filter { $0.chronicleNumber == number && $0.id != progress.id }
            .map { "\($0.session.adventure.shownTitle) (\(SessionDateText.day($0.date)))" }
        return names.isEmpty ? nil : "Also the number of \(names.formatted(.list(type: .and)))."
    }
}
