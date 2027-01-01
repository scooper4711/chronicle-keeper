import ChronicleKeeperAccount
import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// How the adventures table orders its rows.
enum AdventureSort: String, CaseIterable, Identifiable {
    /// The site's own order: newest first.
    case date
    /// The order credit was actually banked (`SessionProgress.applyOrder`): a held Chronicle sorts with the
    /// sessions that finally caught the character up to it, not where it was originally played.
    case level

    var id: Self { self }
    var displayName: String { self == .date ? "Date" : "Level" }
}

/// Every session the character has, with the track each one counted on and the XP it gave. Sortable by date
/// (the site's own order, newest first) or by the order credit was actually banked (see `AdventureSort`).
struct AdventuresTable: View {
    let record: CharacterRecord
    let store: CharacterStore
    @State private var sort = AdventureSort.date
    /// The room the page gives the section, or nil before it is laid out.
    @State private var width: Double?
    /// Whether a row has something open, such as the confirmation of its sheet.
    @State private var rowIsPresenting = false
    /// The layout kept while a row has something open, which would close with the row (R12.11).
    @State private var keptRows: AdventureRows?
    @Environment(\.dynamicTypeSize) private var typeSize

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    private var sessions: [SessionProgress] {
        guard sort == .level else { return record.sessions }
        return record.sessions.sorted { $0.applyOrder < $1.applyOrder }
    }

    var body: some View {
        VStack(spacing: 0) {
            widthReader
            section.onRowPresentation($rowIsPresenting)
        }
        .onChange(of: rowIsPresenting) { keptRows = rowIsPresenting ? fittingRows : nil }
    }

    /// Takes the width offered, whatever the rows below take: measured on the rows, too wide a grid would report
    /// itself as the room there is.
    private var widthReader: some View {
        Color.clear.frame(height: 0)
            .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
    }

    private var section: some View {
        CollapsibleSection(UnreportedText.adventuresTitle(of: record), id: "adventures") {
            controls
        } content: {
            if sessions.isEmpty {
                Text("No sessions on paizo.com yet.").quiet()
            } else if isCompact {
                compactList
            } else {
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                    header
                    ForEach(sessions) { progress in
                        Divider()
                        AdventureRow(cells: AdventureCells(progress: progress, record: record, store: store))
                    }
                }
            }
        }
    }

    /// What the section's title has beside it. At the accessibility text sizes the sort order goes under the buttons:
    /// beside both of them it broke up letter by letter (#225).
    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            HStack {
                AddChronicleMenu(record: record, store: store, isCompact: isCompact)
                ShowFolderButton(
                    library: store.chronicleLibrary,
                    characterFolder: store.chronicleLibrary?.characterFolder(number: record.id),
                    isNarrow: isCompact)
            }
            SortChoice(sort: $sort, width: isCompact ? 120 : 160, isStacked: isCompact && !typeSize.isAccessibilitySize)
        }
    }

    /// Where the six columns don't fit, each session gets two lines instead: on an iPhone, and on an iPad or in a
    /// window with little room (#191).
    private var isCompact: Bool { rows != .columns }

    private var rows: AdventureRows { keptRows ?? fittingRows }

    /// At the accessibility text sizes neither the columns nor the two lines fit, whatever the device (#225).
    private var fittingRows: AdventureRows {
        if typeSize.isAccessibilitySize { return .stacked }
        #if os(iOS)
        let isCompactDevice = sizeClass == .compact
        #else
        let isCompactDevice = false
        #endif
        return AdventureRows.fitting(width: width, isCompactDevice: isCompactDevice)
    }

    /// Not lazy: a lazy stack's estimated height changes when the rows are reordered, and the section's painted frame,
    /// sized by it, then had more or less room above the title than below it (chronicle-keeper#90).
    private var compactList: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(sessions) { progress in
                Divider()
                let cells = AdventureCells(
                    progress: progress, record: record, store: store, showsNumberUnderTitle: true)
                if rows == .stacked { StackedAdventureRow(cells: cells) } else { CompactAdventureRow(cells: cells) }
            }
        }
    }

    private var header: some View {
        GridRow {
            Text("Date")
            Text("No.").help("The number of the Chronicle").accessibilityLabel("Chronicle number")
            Text("Lv").help("The character's level when they played it")
            Text("Adventure")
            Text("Track")
            Text("Progress")
        }
        .font(.caption.bold())
        .quiet()
    }
}

/// One session as a grid row: when and at what level it was played, what it was (its kind, XP and reputation in
/// small gray text under the title, which gets the room), how it counted, and a menu to correct its track.
struct AdventureRow: View {
    let cells: AdventureCells

    var body: some View {
        GridRow {
            cells.date
            cells.number
            cells.level
            VStack(alignment: .leading, spacing: 2) {
                cells.title
                cells.caption
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .chronicleDropTarget(for: cells.sheet)
            cells.trackMenu
            cells.progressCell
        }
        .font(.callout)
    }
}

/// One session on two lines, for narrow screens: the adventure, then its date, level, kind, reputation, track and XP.
/// The note about the XP has the line below, as beside it the note broke up the date and the kind on a phone (#270).
/// Where the facts don't fit on one line, the track and XP get their own, with the note at its end.
struct CompactAdventureRow: View {
    let cells: AdventureCells

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            cells.title
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 8) { played; Spacer(minLength: 0); counted }
                    note
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) { played }
                    HStack(alignment: .firstTextBaseline, spacing: 8) { counted; note }
                }
            }
            cells.progressCell
            .font(.caption)
            .quiet()
        }
        .font(.callout)
        .chronicleDropTarget(for: cells.sheet)
    }

    @ViewBuilder private var played: some View {
        cells.date
        HStack(spacing: 2) { Text("Lv"); cells.level }
        Text(cells.progress.kind.displayName)
        HStack(spacing: 2) { Text("Rep"); cells.reputation }
    }

    private var note: some View { cells.xpNote.font(.caption).quiet() }

    @ViewBuilder private var counted: some View {
        cells.trackMenu
        HStack(spacing: 2) { cells.xpAwarded; Text("XP") }
    }
}

/// One session at the accessibility text sizes: the adventure, then its date, its level and track, its kind, XP and
/// reputation, and its progress, each on a line of its own that wraps between words (#225).
struct StackedAdventureRow: View {
    let cells: AdventureCells

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Without it some titles gave up their second line ("Pathfinder…"): seen on screen, cause unknown.
            cells.title.fixedSize(horizontal: false, vertical: true)
            cells.date
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { level; cells.trackMenu }
                VStack(alignment: .leading, spacing: 8) { level; cells.trackMenu }
            }
            cells.caption
            cells.progressCell
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .chronicleDropTarget(for: cells.sheet)
    }

    private var level: some View {
        HStack(spacing: 8) { Text("Lv"); cells.level }
    }
}
