import ArtPieces
import ChronicleKeeperSkinUI
import Foundation
import PaintedSkins
import Testing

/// The painted skins of the app and of Chronicle Keeper for Android. Without this, a skin or a group of faces that
/// got lost would only show as an app that draws itself, or a part of itself, flat.
@MainActor
struct AppSkinCatalogTests {
    /// Art without a single piece, so the catalog names every piece it asks for. CI doesn't have the real art.
    private let noArt = SkinArt(folder: URL(filePath: "/no-art-here", directoryHint: .isDirectory))

    @Test(arguments: [SkinID.parchment, .starship], SkinGroup.allCases)
    func eachSkinDrawsEveryGroup(skin: SkinID, group: SkinGroup) {
        let pieces = SkinTable(id: skin, faces: [:]).adding(group).pieces
        let asked = Set(AppSkinCatalog.catalog.missingPieces(for: skin, in: noArt))
        #expect(!pieces.isEmpty)
        #expect(pieces.isSubset(of: asked), "Missing: \(pieces.subtracting(asked).sorted())")
    }

    @Test func eachSkinDrawsTheSharedFaces() {
        for table in [SkinTable.parchment, .starship] {
            let asked = Set(AppSkinCatalog.catalog.missingPieces(for: table.id, in: noArt))
            #expect(table.pieces.isSubset(of: asked), "\(table.id)")
        }
    }
}
