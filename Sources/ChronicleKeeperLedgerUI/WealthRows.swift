import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import SwiftUI

/// The widths of the ledger's number columns, so every amount lines up under its header like a spreadsheet.
enum LedgerColumn {
    static let income: CGFloat = 110
    static let change: CGFloat = 90
    static let balance: CGFloat = 90
    static let actions: CGFloat = 24
    static let spacing: CGFloat = 8
    static let minimumLabel: CGFloat = 120
    /// A field line's label beside its amount where the columns don't all fit (#211): room for a word such as
    /// "Starting" or "credits", so the label wraps between words, never inside one.
    static let compactLabel: CGFloat = 70
}

/// What a ledger line does where its columns don't all fit.
enum LedgerNarrowLine {
    /// Its label goes above its figures: a purchase's name needs the room.
    case labelAbove
    /// A line with a field ("Starting gold", "Credits earned") keeps its label beside its one amount, wrapped
    /// between words, and goes above only where even that doesn't fit, as on a small iPhone (#211).
    case labelBesideAmount
}

/// Which column a line's amount goes in: money coming in (treasure and earned income), or bought and sold.
enum LedgerAmountColumn {
    case income
    case boughtAndSold
}

/// A ledger line's columns: what it is, money coming in (treasure and earned income), money spent or got back from
/// a sale, the balance after it, and its menu. The label wraps inside its column, so the figures stay under their
/// titles; where they don't all fit, the figures go on a second line, without the empty column. A line with a field
/// first tries its label beside its one amount (`LedgerNarrowLine`, #211). A note (a sheet's, a warning) goes under
/// the label, and where the label is beside the amount, under the whole line at full width. At the accessibility text
/// sizes no figure fits its column, so everything goes one under the other and the balance says what it is (#236).
struct LedgerLineLayout<Label: View, Note: View, Amount: View, Actions: View>: View {
    let balance: Int
    let column: LedgerAmountColumn
    let context: LedgerContext
    var narrow = LedgerNarrowLine.labelAbove
    @ViewBuilder let label: () -> Label
    @ViewBuilder let note: () -> Note
    @ViewBuilder let amount: () -> Amount
    @ViewBuilder let actions: () -> Actions
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group { if typeSize.isAccessibilitySize { stacked } else { columns } }
            .font(.callout)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 4) {
            label()
            note()
            amount()
            HStack(alignment: .firstTextBaseline, spacing: LedgerColumn.spacing) {
                Text("Balance \(context.format(balance))").monospacedDigit()
                    .modifier(FigureInk(isNegative: balance < 0))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("ledger-balance")
                actions()
            }
        }
    }

    private var columns: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: LedgerColumn.spacing) {
                // A small ideal width, so ViewThatFits measures the label as wrapped rather than on one line.
                VStack(alignment: .leading, spacing: 4) { label(); note() }
                    .frame(minWidth: LedgerColumn.minimumLabel, idealWidth: LedgerColumn.minimumLabel,
                           maxWidth: .infinity, alignment: .leading)
                incomeCell
                changeCell
                balanceAndActions
            }
            if narrow == .labelBesideAmount {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: LedgerColumn.spacing) {
                        // Its full height, or a label measured as wrapped is drawn on one line and cut
                        // ("Starting cre…").
                        label().fixedSize(horizontal: false, vertical: true)
                            .frame(minWidth: LedgerColumn.compactLabel, idealWidth: LedgerColumn.compactLabel,
                                   maxWidth: .infinity, alignment: .leading)
                        ownCell
                        balanceAndActions
                    }
                    // No width of its own to measure, so a long note doesn't refuse this layout: it wraps under the
                    // line at the line's full width.
                    note().fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                label()
                note()
                HStack(spacing: LedgerColumn.spacing) {
                    Spacer(minLength: 0)
                    ownCell
                    balanceAndActions
                }
            }
        }
    }

    init(balance: Int, column: LedgerAmountColumn, context: LedgerContext, narrow: LedgerNarrowLine = .labelAbove,
         @ViewBuilder label: @escaping () -> Label, @ViewBuilder note: @escaping () -> Note,
         @ViewBuilder amount: @escaping () -> Amount, @ViewBuilder actions: @escaping () -> Actions) {
        (self.balance, self.column, self.context, self.narrow) = (balance, column, context, narrow)
        (self.label, self.note, self.amount, self.actions) = (label, note, amount, actions)
    }

    /// The line's amount in its own column, without the empty one.
    @ViewBuilder private var ownCell: some View {
        if column == .income { incomeCell } else { changeCell }
    }

    private var incomeCell: some View {
        Group { if column == .income { amount() } else { Text("") } }
            .frame(width: LedgerColumn.income, alignment: .trailing)
    }

    private var changeCell: some View {
        Group { if column == .income { Text("") } else { amount() } }
            .frame(width: LedgerColumn.change, alignment: .trailing)
    }

    private var balanceAndActions: some View {
        HStack(spacing: LedgerColumn.spacing) {
            MoneyText(amount: balance, context: context)
                .frame(width: LedgerColumn.balance, alignment: .trailing)
                .accessibilityLabel("Balance \(context.format(balance))")
            actions().frame(width: LedgerColumn.actions)
        }
    }
}

extension LedgerLineLayout where Note == EmptyView {
    /// A line without a note.
    init(balance: Int, column: LedgerAmountColumn, context: LedgerContext, narrow: LedgerNarrowLine = .labelAbove,
         @ViewBuilder label: @escaping () -> Label, @ViewBuilder amount: @escaping () -> Amount,
         @ViewBuilder actions: @escaping () -> Actions) {
        self.init(balance: balance, column: column, context: context, narrow: narrow, label: label,
                  note: { EmptyView() }, amount: amount, actions: actions)
    }
}

/// The column titles over the ledger's lines. At the accessibility text sizes the lines have no columns (#236).
struct LedgerHeader: View {
    let currency: Currency
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !typeSize.isAccessibilitySize { titles }
    }

    private var titles: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: LedgerColumn.spacing) {
                Text("Adventure or Item")
                    .frame(minWidth: LedgerColumn.minimumLabel, idealWidth: LedgerColumn.minimumLabel,
                           maxWidth: .infinity, alignment: .leading)
                Text(currency == .credits ? "Credits & Earned Income" : "Treasure & Earned Income")
                    .frame(width: LedgerColumn.income, alignment: .trailing)
                Text("Bought & Sold").frame(width: LedgerColumn.change, alignment: .trailing)
                Text("Balance").frame(width: LedgerColumn.balance, alignment: .trailing)
                Text("").frame(width: LedgerColumn.actions)
            }
            // Where they don't, a line with a field keeps its label beside its one amount (#211).
            HStack(alignment: .bottom, spacing: LedgerColumn.spacing) {
                Text("Adventure or Item")
                    .frame(minWidth: LedgerColumn.compactLabel, idealWidth: LedgerColumn.compactLabel,
                           maxWidth: .infinity, alignment: .leading)
                Text("Amount").frame(width: LedgerColumn.income, alignment: .trailing)
                Text("Balance").frame(width: LedgerColumn.balance, alignment: .trailing)
                Text("").frame(width: LedgerColumn.actions)
            }
            // Where even that doesn't fit, each line puts its figures on a second line and needs no titles. A
            // real view, since ViewThatFits skips an EmptyView and would keep the row that is too wide.
            Color.clear.frame(width: 0, height: 0)
        }
        .multilineTextAlignment(.trailing)
        .font(.caption.bold())
        .quiet()
        .padding(.horizontal, 6)
    }
}

/// The line a group opens with: the starting funds, or the field for what an adventure gave (R5.1, R5.2).
struct OpeningLine: View {
    let group: LedgerGroup
    let line: LedgerLine
    let context: LedgerContext

    var body: some View {
        LedgerLineLayout(balance: line.balance, column: .income, context: context, narrow: .labelBesideAmount) {
            Text(label)
        } note: {
            if case .session(let progress) = group.place {
                context.sheetNote(progress)
                if !progress.counts {
                    Text(DuplicateText.goldNote).font(.caption).alerting(.duplicate)
                        .accessibilityIdentifier("duplicate-gold-note")
                }
            }
        } amount: {
            // A repeat no Replay covers shows its gold, but it can't be typed (R5.12).
            field.disabled(group.isLocked)
        } actions: {
            // Holds the menu's column, so this balance lines up with those of the purchases.
            Text("")
        }
    }

    /// Words as the chronicle has them.
    private var label: String {
        let money = context.currency == .credits ? "credits" : "gold"
        return group.place == .start ? "Starting \(money)" : "\(money.capitalized) earned"
    }

    @ViewBuilder private var field: some View {
        switch group.place {
        case .start:
            let campaignAmount = context.rules.startingFunds(level: context.record.settings.startingLevel)
            MoneyField(label: "Starting funds", amount: context.wealth.startingFunds,
                       placeholder: context.format(campaignAmount), currency: context.currency) { amount in
                context.change { wealth, _ in wealth.startingFunds = amount }
            }
        case .session(let progress):
            let key = group.id
            MoneyField(label: "Earned on \(group.title)", amount: context.wealth.earned[key],
                       placeholder: hint(for: progress), currency: context.currency) { amount in
                context.change { wealth, _ in wealth.earned[key] = amount }
            }
        case .unlisted:
            EmptyView()
        }
    }

    /// The most the adventure could have given at the level it was played, only as a hint (R5.2).
    private func hint(for progress: SessionProgress) -> String {
        context.rules.fundsHint(level: progress.goldLevel).map { "up to \(context.format($0))" }
            ?? "From the chronicle"
    }
}

/// A sale, under the adventure it followed: "Sold: Longsword" and what it brought back (R5.4).
struct SaleLine: View {
    let purchase: Purchase
    let line: LedgerLine
    let context: LedgerContext

    var body: some View {
        LedgerLineLayout(balance: line.balance, column: .boughtAndSold, context: context) {
            HStack(spacing: 4) {
                ItemIcon(itemID: purchase.itemID).opacity(0.6)
                Text("Sold: \(purchase.name)" + (purchase.quantity > 1 ? " ×\(purchase.quantity)" : ""))
                    .quiet()
            }
        } amount: {
            MoneyChangeText(amount: line.amount, context: context)
        } actions: {
            Menu { menu } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).fixedSize()
                .accessibilityLabel("Actions for the sale of \(purchase.name)")
        }
        .contentShape(Rectangle())
        .contextMenu { menu }
        .draggable(LedgerDragItem(kind: .sale, purchaseID: purchase.id).text)
    }

    @ViewBuilder private var menu: some View {
        Menu("Move To") {
            DestinationButtons(context: context, from: purchase.boughtAfter) { key in
                context.change { wealth, order in wealth.sell(purchase.id, after: key, in: order) }
            }
        }
        Button("Undo Sale") {
            context.change { wealth, _ in wealth.undoSale(of: purchase.id) }
        }
    }
}

/// One button per place a line can go: starting funds and each adventure, from `from` on when given. When there's
/// none, says what to do instead of showing an empty menu.
struct DestinationButtons: View {
    let context: LedgerContext
    let from: String?
    let choose: (String) -> Void

    var body: some View {
        let groups = context.destinations(from: from)
        if groups.isEmpty {
            // A purchase whose adventure paizo.com no longer lists can't be placed against the others.
            Text("Move the purchase to an adventure first")
        }
        ForEach(groups) { group in
            Button(group.title) { choose(group.id) }
        }
    }
}
