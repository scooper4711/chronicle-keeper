import ChronicleKeeperKit
import ChronicleKeeperSkinUI
import PaintedSkins
import SwiftUI

/// The app's look: the user's choice, kept per device, and the art it needs (chronicle-keeper#79).
enum AppSkins {
    /// One Style setting for the whole app, Painted until chosen (tabletop-kit#191).
    static let style = SkinStyleSetting.app

    @MainActor static let art: SkinArt = Bundle.module.url(forResource: "SkinArt", withExtension: nil)
        .map { SkinArt(folder: $0) } ?? .none
    @MainActor static var catalog: SkinCatalog { AppSkinCatalog.catalog }
    /// Without the art there is nothing to choose.
    @MainActor static var offersStyle: Bool { catalog.offersStyle(in: art) }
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

    /// The screen behind a page, and the bar over it.
    func skinnedPage() -> some View {
        modifier(SkinnedPage())
    }
}

private struct SkinScope: ViewModifier {
    let game: SkinGame
    @AppStorage(AppSkins.style) private var style

    func body(content: Content) -> some View {
        content
            .environment(\.skin, AppSkins.catalog.skin(style, for: game, art: AppSkins.art))
            .recordingDeviceColorScheme()
    }
}

private struct SkinnedPage: ViewModifier {
    @Environment(\.skin) private var skin
    @Environment(\.paintsBar) private var paintsBar

    func body(content: Content) -> some View {
        if let bar = skin.face(.bar) {
            let page = content
                .scrollContentBackground(.hidden)
                .background { SkinBackground { Color.clear }.ignoresSafeArea() }
            if paintsBar { painted(page, bar: bar) } else { page }
        } else {
            content
        }
    }

    private func painted(_ page: some View, bar: SkinFace) -> some View {
        page
            #if os(iOS)
            .toolbarBackground(bar.ground.color, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            #else
            .toolbarBackground(bar.ground.color, for: .windowToolbar)
            .toolbarBackground(.visible, for: .windowToolbar)
            .toolbarColorScheme(.dark, for: .windowToolbar)
            #endif
    }
}

extension EnvironmentValues {
    /// Whether a painted page paints the bar over it as well. Not in a Mac's sheet, where the title stays black.
    @Entry var paintsBar = true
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
