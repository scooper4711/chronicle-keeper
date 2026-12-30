import PaintedSkins

/// The painted skins with every face the app draws. Here, and not beside the Style setting in ChronicleKeeperUI, so
/// that ChronicleKeeperSkinsExport can write them for Chronicle Keeper for Android.
package enum AppSkinCatalog {
    @MainActor package static let catalog = SkinCatalog(
        tables: [SkinTable.parchment, .starship].map { table in SkinGroup.allCases.reduce(table) { $0.adding($1) } })
}
