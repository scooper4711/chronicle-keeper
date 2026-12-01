import ChronicleKeeperKit
import PaintedSkins
import SwiftUI

/// The app's look: the user's choice, kept per device, and the art it needs (chronicle-keeper#79).
enum AppSkins {
    static let styleKey = "style"
    static let standard = SkinStyle.painted

    @MainActor static let art: SkinArt = Bundle.module.url(forResource: "SkinArt", withExtension: nil)
        .map { SkinArt(folder: $0) } ?? .none
    @MainActor static let catalog = SkinCatalog(
        tables: [SkinTable.parchment, .starship].map { table in SkinGroup.allCases.reduce(table) { $0.adding($1) } })
    /// Without the art there is nothing to choose.
    @MainActor static let isPaintable = !catalog.completeSkins(in: art).isEmpty
}

extension Campaign {
    /// The game whose skin the campaign's characters wear.
    var skinGame: SkinGame {
        switch self {
        case .starfinder1, .starfinder2: .starfinder
        case .pathfinder1, .pathfinder2, .other: .pathfinder
        }
    }
}

extension View {
    /// Paints everything inside as the user chose, for one game. A list may hold sections of both.
    func skinned(for game: SkinGame) -> some View {
        modifier(SkinScope(game: game))
    }

    /// Small, secondary text: the face's own quiet ink, as half of a painted ink isn't readable.
    func quiet() -> some View {
        skinInk(.secondary) { $0.foregroundStyle(.secondary) }
    }

    /// Text that says something is wrong, or may be.
    func alerting(_ flat: Color) -> some View {
        modifier(AlertingInk(flat: flat))
    }

    /// A part of the page in its edge, with room for it. Flat has neither.
    func edged(_ edge: SkinEdge) -> some View {
        modifier(Edged(edge: edge))
    }

    /// The screen behind a page, and the bar over it.
    func skinnedPage() -> some View {
        modifier(SkinnedPage())
    }
}

extension EnvironmentValues {
    /// The device's color scheme, where a face inside may need the other one.
    @Entry var systemColorScheme = ColorScheme.light
}

extension View {
    /// The system's own look, for a sheet opened from inside a painted face: its ground is the system's, so the face's
    /// ink and color scheme must not reach it. Flat is left as it is.
    func systemLook() -> some View {
        modifier(SystemLook())
    }
}

private struct SystemLook: ViewModifier {
    @Environment(\.skin) private var skin
    @Environment(\.systemColorScheme) private var scheme

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content
                .foregroundStyle(Color.primary)
                .tint(nil)
                .environment(\.skinInk, nil)
                .environment(\.skin, .flat)
                .environment(\.colorScheme, scheme)
        }
    }
}

private struct SkinScope: ViewModifier {
    let game: SkinGame
    @AppStorage(AppSkins.styleKey) private var style = AppSkins.standard
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .environment(\.skin, AppSkins.catalog.skin(style, for: game, art: AppSkins.art))
            .environment(\.systemColorScheme, scheme)
    }
}

private struct AlertingInk: ViewModifier {
    let flat: Color
    @Environment(\.skin) private var skin
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.foregroundStyle(color)
    }

    /// Dark on paper and light on metal, at 4.5:1 or better on both.
    private var color: Color {
        guard skin.id != .flat else { return flat }
        return scheme == .light ? Color(red: 0.48, green: 0.07, blue: 0.04) : Color(red: 1, green: 0.64, blue: 0.5)
    }
}

private struct Edged: ViewModifier {
    let edge: SkinEdge
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content
                .skinEdgePadding(edge)
                .skinEdge(edge) { $0 }
        }
    }
}

private struct SkinnedPage: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if let bar = skin.face(.bar) {
            content
                .scrollContentBackground(.hidden)
                .background { SkinBackground { Color.clear }.ignoresSafeArea() }
                #if os(iOS)
                .toolbarBackground(bar.ground.color, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
                #else
                .toolbarBackground(bar.ground.color, for: .windowToolbar)
                .toolbarBackground(.visible, for: .windowToolbar)
                .toolbarColorScheme(.dark, for: .windowToolbar)
                #endif
        } else {
            content
        }
    }
}

/// How far something has come. A painted bar is taller than the system's line, which would leave it no room.
struct ProgressGauge: View {
    let value: Double
    let width: CGFloat
    @Environment(\.skin) private var skin

    var body: some View {
        SkinGauge(value: value, total: 1) {
            ProgressView(value: min(max(value, 0), 1)).progressViewStyle(.linear)
                .frame(height: skin.id == .flat ? nil : 12)
        }
        .frame(maxWidth: width)
    }
}

/// The Style setting, where the build has the art.
struct StylePicker: View {
    @AppStorage(AppSkins.styleKey) private var style = AppSkins.standard

    var body: some View {
        if AppSkins.isPaintable {
            Picker("Style", selection: $style) {
                ForEach(SkinStyle.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
        }
    }
}

/// The room around a page. Painted parts bring room of their own inside their edges.
struct PageRoom: ViewModifier {
    @Environment(\.skin) private var skin
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #else
    private let isCompact = false
    #endif

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 20)
            .padding(.horizontal, skin.id != .flat && isCompact ? 6 : 20)
    }
}

/// A field to type in: painted, a box in the skin; flat, the system's.
struct SkinnedField: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content.textFieldStyle(.roundedBorder)
        } else {
            content.textFieldStyle(.plain)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .skinFace(.field) { $0 }
        }
    }
}

/// A group's title on its plate; a locked group's is gray. Flat has no plate.
struct GroupHeaderPaint: ViewModifier {
    let isLocked: Bool
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        if skin.id == .flat {
            content
        } else {
            content.padding(.horizontal, 10).padding(.vertical, 8)
                .skinFace(.groupHeader) { $0 }
                .grayscale(isLocked ? 1 : 0)
        }
    }
}

/// The room around a ledger group's title. Painted, its plate is as wide as the stripes under it.
struct LedgerTitleRoom: ViewModifier {
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content.padding(.horizontal, room)
    }

    /// Starship's plate has a dark rim, so it is its teal that meets the stripes.
    private var room: CGFloat {
        switch skin.id {
        case .flat: 6
        case .starship: 0
        default: LedgerStripe.paintedRoom
        }
    }
}

/// A ledger line's stripe. Its content is 6 points from the ledger's side in both styles, under the column titles.
struct LedgerStripe: ViewModifier {
    static let paintedRoom: CGFloat = 3

    let isFilled: Bool
    @Environment(\.skin) private var skin

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 6 - room)
            .background(isFilled ? Color.primary.opacity(0.05) : .clear)
            .padding(.horizontal, room)
    }

    private var room: CGFloat { skin.id == .flat ? 0 : Self.paintedRoom }
}

#if os(macOS)
/// Style in the Mac's View menu.
struct StyleCommands: Commands {
    var body: some Commands {
        CommandGroup(after: .sidebar) {
            StylePicker()
        }
    }
}
#endif
