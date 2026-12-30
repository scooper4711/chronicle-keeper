import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// Sell Inventory, beside Add Purchase (R5.15): opens a list of what was bought before this adventure and isn't
/// sold yet. Shows nothing when there's nothing to sell.
struct SellInventoryButton: View {
    let group: LedgerGroup
    let context: LedgerContext
    @State private var isChoosing = false

    var body: some View {
        if !sellable.isEmpty {
            Button { isChoosing = true } label: { Label("Sell Inventory", systemImage: "arrow.uturn.left.circle") }
                .buttonStyle(.borderless).font(.callout)
                .accessibilityHint("Sells things bought before \(group.title)")
                .accessibilityIdentifier("sell-inventory")
                .sheet(isPresented: $isChoosing) {
                    SellInventorySheet(group: group, items: sellable, context: context)
                        #if os(macOS)
                        // Its foot is the system's, so the page's reddish buttons aren't readable there in dark.
                        .systemLook()
                        #endif
                }
        }
    }

    private var sellable: [Purchase] {
        context.wealth.sellable(after: group.id, in: context.ledger.order)
    }
}

/// The list to sell from: each item with where it was bought and what it brings back, and one button that sells
/// what's ticked, with the total.
struct SellInventorySheet: View {
    let group: LedgerGroup
    let items: [Purchase]
    let context: LedgerContext
    @State private var chosen: Set<String> = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items, id: \.id) { item in row(item) }
                } footer: {
                    Text("Bought before this adventure and not sold yet. Selling gives back half the price.")
                }
            }
            .navigationTitle("Sell Inventory")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.readableAtSheetFoot()
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(sellTitle) { sell() }.disabled(ticked.isEmpty).accessibilityIdentifier("sell-chosen")
                }
            }
        }
        .frame(minWidth: 360, minHeight: 360)
    }

    private func row(_ item: Purchase) -> some View {
        Toggle(isOn: binding(for: item.id)) {
            LargeTextStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name + (item.quantity > 1 ? " ×\(item.quantity)" : ""))
                    Text(boughtWhere(item)).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(context.formatChange(item.saleValue)).monospacedDigit()
            }
        }
        #if os(iOS)
        .toggleStyle(CheckboxStyle())
        #else
        .toggleStyle(.checkbox)
        #endif
    }

    /// What's ticked and still listed: the list can change under the user when another device syncs.
    private var ticked: [Purchase] {
        items.filter { chosen.contains($0.id) }
    }

    private var sellTitle: String {
        let total = ticked.reduce(0) { $0 + $1.saleValue }
        return ticked.isEmpty ? "Sell" : "Sell \(ticked.count) · \(context.formatChange(total))"
    }

    private func boughtWhere(_ item: Purchase) -> String {
        let title = context.ledger.groups.first { $0.id == item.boughtAfter }?.title ?? "an earlier adventure"
        return item.boughtAfter.isEmpty ? title : "Bought after \(title)"
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(get: { chosen.contains(id) }, set: { if $0 { chosen.insert(id) } else { chosen.remove(id) } })
    }

    private func sell() {
        let ids = ticked.map(\.id)
        context.change { wealth, order in wealth.sell(ids, after: group.id, in: order) }
        dismiss()
    }
}

#if os(iOS)
/// A tick box, as macOS draws one, for a list where several things are chosen.
private struct CheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.title3).foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                configuration.label
            }
            // The whole row ticks, not just what's drawn: the gap between name and price is wide on an iPad.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}
#endif
