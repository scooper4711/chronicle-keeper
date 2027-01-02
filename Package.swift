// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ChronicleKeeper",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "ChronicleKeeperKit", targets: ["ChronicleKeeperKit"]),
        .library(name: "ChronicleKeeperUI", targets: ["ChronicleKeeperUI"]),
        .executable(name: "ItemPrices", targets: ["ItemPrices"]),
        .executable(name: "ChronicleKeeper", targets: ["ChronicleKeeper"])
    ],
    dependencies: [
        .package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.14.4"),
        .package(url: "https://github.com/scooper4711/tabletop-kit.git", from: "1.69.0"),
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19")
    ],
    targets: [
        // The published adventures the app ships with: their numbers, names, levels and covers. It uses only the
        // kit's types, so that it can move there when a second app wants them (#202).
        .target(
            name: "PublishedAdventures",
            dependencies: [.product(name: "OrganizedPlay", package: "tabletop-kit")],
            resources: [.copy("Resources/adventures.json")]
        ),
        // The fields of a saved object that this version doesn't know, kept so that saving it again loses nothing. It
        // uses nothing.
        .target(name: "KeptFields"),
        // Counting a character's Chronicles and settling a day's order by their numbers (#308). It uses nothing.
        .target(name: "ChronicleNumbers"),
        // Opens a zip archive that may come from a stranger, and makes one. It knows nothing of backups.
        .target(name: "ZipFiles", dependencies: [.product(name: "ZIPFoundation", package: "ZIPFoundation")]),
        // The CSV files of a backup and an import (#310): what the player's records look like in them, and back.
        .target(name: "RecordFiles", dependencies: ["ChronicleKeeperKit", "PublishedAdventures"]),
        // What an import of such files would do to the player's records (#310): one function, which writes nothing.
        .target(name: "RecordImport", dependencies: ["ChronicleKeeperKit", "PublishedAdventures", "RecordFiles"]),
        .target(
            name: "ChronicleKeeperKit",
            dependencies: [
                "ChronicleNumbers", "KeptFields", "PublishedAdventures",
                .product(name: "OrganizedPlay", package: "tabletop-kit"),
                .product(name: "PictureText", package: "tabletop-kit"),
                .product(name: "TablesideShared", package: "tabletop-kit")
            ],
            resources: [.copy("Resources/Items")]
        ),
        // Where a player's record comes from and is kept: paizo.com's pages, the files on disk, iCloud and the store
        // the screens read. Not the kit's TablesideAccounts, which only keeps the password and shows the sign-in form.
        .target(
            name: "ChronicleKeeperAccount",
            dependencies: [
                "ChronicleKeeperKit", "KeptFields", "PublishedAdventures",
                .product(name: "SwiftSoup", package: "SwiftSoup"),
                .product(name: "OrganizedPlay", package: "tabletop-kit"),
                .product(name: "TablesideAccounts", package: "tabletop-kit"),
                .product(name: "TablesideShared", package: "tabletop-kit")
            ]
        ),
        // The fictional account for trying the app without signing in, for App Review, screenshots and UI tests.
        .target(
            name: "ChronicleKeeperDemo",
            dependencies: [
                "ChronicleKeeperAccount", "ChronicleKeeperKit",
                .product(name: "OrganizedPlay", package: "tabletop-kit")
            ]
        ),
        // The one-time notice about sessions that count differently since the app knows more levels (#202). It can go
        // when every player has had it.
        .target(
            name: "LevelNotice",
            dependencies: ["ChronicleKeeperAccount", "ChronicleKeeperKit", "PublishedAdventures"]
        ),
        // Which main window a character picked in a window of its own goes to, on the Mac (#305). It uses nothing.
        .target(name: "CharacterPicks"),
        // The gold and purchases ledger (R5), apart from the rest of the UI so each package stays a size one can
        // keep in mind (5,000 code lines; Stephen, 2026-12-22). ChronicleKeeperUI uses it, never the reverse.
        // Chronicle Keeper's own ink and sections, which both UI targets use.
        .target(name: "ChronicleKeeperSkinUI", dependencies: [.product(name: "PaintedSkins", package: "tabletop-kit")]),
        .target(
            name: "ChronicleKeeperLedgerUI",
            dependencies: [
                "ChronicleKeeperAccount", "ChronicleKeeperKit",
                "ChronicleKeeperSkinUI",
                .product(name: "PaintedSkins", package: "tabletop-kit")
            ],
            resources: [.copy("Resources/ItemIcons")]
        ),
        .target(
            name: "ChronicleKeeperUI",
            dependencies: [
                "ChronicleKeeperKit", "ChronicleKeeperLedgerUI", "ChronicleKeeperSkinUI", "ChronicleKeeperDemo",
                "CharacterPicks", "ChronicleNumbers", "LevelNotice",
                .product(name: "AppNotices", package: "tabletop-kit"),
                .product(name: "DocumentCapture", package: "tabletop-kit"),
                .product(name: "TablesideAccounts", package: "tabletop-kit"),
                .product(name: "PaintedSkins", package: "tabletop-kit"),
                .product(name: "ArtPieces", package: "tabletop-kit"),
                .product(name: "TablesideShared", package: "tabletop-kit")
            ],
            resources: [
                .copy("Resources/Factions"), .copy("Resources/SkinArt"),
                .process("Resources/Symbols.xcassets")
            ]
        ),
        // The macOS entry point; the app itself lives in ChronicleKeeperUI so the iPad app can share it.
        .executableTarget(name: "ChronicleKeeper", dependencies: ["ChronicleKeeperUI"]),
        // Writes the painted skins as data for Chronicle Keeper for Android (scripts/make-android-bundle.py).
        .executableTarget(name: "ChronicleKeeperSkinsExport", dependencies: [
            "ChronicleKeeperSkinUI", .product(name: "PaintedSkins", package: "tabletop-kit")
        ]),
        // Reads the pf2e item data into the price list (`make items`).
        .target(name: "ItemPriceImport", dependencies: [
            "ChronicleKeeperKit",
            .product(name: "CreatureImport", package: "tabletop-kit"),
            .product(name: "Bestiary", package: "tabletop-kit"),
            .product(name: "SourceAttribution", package: "tabletop-kit")
        ]),
        .executableTarget(name: "ItemPrices", dependencies: ["ItemPriceImport"]),
        .testTarget(name: "ZipFilesTests", dependencies: [
            "ZipFiles", .product(name: "ZIPFoundation", package: "ZIPFoundation")
        ]),
        .testTarget(name: "RecordFilesTests", dependencies: ["ChronicleKeeperKit", "RecordFiles", "ZipFiles"]),
        .testTarget(
            name: "RecordImportTests", dependencies: ["ChronicleKeeperKit", "RecordFiles", "RecordImport"]),
        .testTarget(name: "ItemPriceImportTests", dependencies: [
            "ItemPriceImport", .product(name: "SourceAttribution", package: "tabletop-kit")
        ]),
        .testTarget(
            name: "ChronicleKeeperKitTests",
            dependencies: [
                "ChronicleKeeperAccount", "ChronicleKeeperKit",
                "ChronicleKeeperDemo",
                "PublishedAdventures",
                "LevelNotice",
                "CharacterPicks",
                "ChronicleNumbers",
                "KeptFields",
                // Only for AppSkinCatalog, which decides which painted skins there are. The Kit knows nothing of it.
                "ChronicleKeeperSkinUI",
                // Only for ItemIconTable, which reads the ledger's icon table.
                "ChronicleKeeperLedgerUI",
                .product(name: "ArtPieces", package: "tabletop-kit"),
                .product(name: "PaintedSkins", package: "tabletop-kit"),
                .product(name: "PictureTextTestSupport", package: "tabletop-kit"),
                .product(name: "TablesideAccounts", package: "tabletop-kit"),
                .product(name: "TablesideAccountsTestSupport", package: "tabletop-kit"),
                .product(name: "TablesideShared", package: "tabletop-kit"),
                .product(name: "TablesideSyncTestSupport", package: "tabletop-kit")
            ],
            resources: [.copy("Fixtures")]
        )
    ]
)
