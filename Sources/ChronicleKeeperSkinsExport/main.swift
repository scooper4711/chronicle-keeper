import ChronicleKeeperSkinUI
import Foundation
import PaintedSkins

/// Writes the app's painted skins as data (tabletop-kit's skin data format) for Chronicle Keeper for Android:
/// `ChronicleKeeperSkinsExport <file>`, which scripts/make-android-bundle.py packs as `SkinArt/skins.json`.
let arguments = CommandLine.arguments.dropFirst()
guard arguments.count == 1, let path = arguments.first else {
    FileHandle.standardError.write(Data("Usage: ChronicleKeeperSkinsExport <skins.json>\n".utf8))
    exit(64)
}
do {
    try AppSkinCatalog.catalog.encodedData().write(to: URL(fileURLWithPath: path), options: .atomic)
} catch {
    FileHandle.standardError.write(Data("Writing the skins to \(path) failed: \(error)\n".utf8))
    exit(1)
}
