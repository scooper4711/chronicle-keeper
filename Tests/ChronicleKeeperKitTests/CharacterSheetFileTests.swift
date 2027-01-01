import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A character's sheet as a link or a file, whichever was given last (R3.3, #82).
@MainActor
struct CharacterSheetFileTests: UnreportedStoreTesting {
    private let json = Data(#"{"name":"Valeria"}"#.utf8)

    @Test(arguments: [
        ("Valeria.pdf", CharacterSheetFile.Kind.pdf), ("fvtt-Actor-valeria.JSON", .foundryExport)
    ])
    func aFileIsAPDFOrAFoundryExport(name: String, kind: CharacterSheetFile.Kind) {
        #expect(CharacterSheetFile.Kind(fileName: name) == kind)
    }

    @Test func anyOtherFileIsNeither() {
        #expect(CharacterSheetFile.Kind(fileName: "Valeria.txt") == nil)
        // A name that is all extension has none, so it is refused rather than saved as no sheet (#137).
        #expect(CharacterSheetFile.Kind(fileName: "..pdf") == nil)
    }

    @Test func aSavedFileIsTheCharactersSheet() throws {
        let library = library()
        try library.saveCharacterSheet(pdf, named: "Valeria.pdf", characterNumber: valeria)
        let sheet = try #require(library.characterSheet(characterNumber: valeria))
        #expect(sheet.name == "Valeria.pdf")
        #expect(sheet.kind == .pdf)
        #expect(sheet.addedAt != nil)
        #expect(sheet.url.path.hasSuffix("123456-2001/Character Sheet/Valeria.pdf"))
        #expect(try Data(contentsOf: sheet.url) == pdf)
        #expect(library.characterSheet(characterNumber: pip) == nil)
    }

    @Test func aNewFileTakesTheOldOnesPlace() throws {
        let library = library()
        try library.saveCharacterSheet(pdf, named: "Valeria.pdf", characterNumber: valeria)
        try library.saveCharacterSheet(json, named: "fvtt-Actor-valeria.json", characterNumber: valeria)
        let sheet = try #require(library.characterSheet(characterNumber: valeria))
        #expect(sheet.kind == .foundryExport)
        let folder = library.characterSheetFolder(characterNumber: valeria)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["fvtt-Actor-valeria.json"])
    }

    @Test(arguments: [String(repeating: "Valeria ", count: 25) + ".pdf", " .pdf", "sheet.pdf/"])
    func aNameThatWouldLoseItsExtensionStillGivesTheSheet(name: String) throws {
        let library = library()
        try library.saveCharacterSheet(json, named: "fvtt-Actor-valeria.json", characterNumber: valeria)
        try library.saveCharacterSheet(pdf, named: name, characterNumber: valeria)
        let sheet = try #require(library.characterSheet(characterNumber: valeria))
        #expect(sheet.kind == .pdf)
        #expect(sheet.name.count <= 120)
        #expect(try Data(contentsOf: sheet.url) == pdf)
    }

    @Test func aNameDifferingOnlyInCaseStillGivesTheSheet() throws {
        let library = library()
        try library.saveCharacterSheet(json, named: "Valeria.pdf", characterNumber: valeria)
        let saved = try library.saveCharacterSheet(pdf, named: "valeria.PDF", characterNumber: valeria)
        let sheet = try #require(library.characterSheet(characterNumber: valeria))
        #expect(sheet.url == saved.url)
        #expect(try Data(contentsOf: sheet.url) == pdf)
        let folder = library.characterSheetFolder(characterNumber: valeria)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 1)
    }

    @Test func aFileOfAnotherKindIsRefused() {
        #expect(throws: RepositoryError.self) {
            try library().saveCharacterSheet(pdf, named: "Valeria.txt", characterNumber: valeria)
        }
    }

    @Test func aFileICloudHasNotBroughtDownIsKnownByItsOwnName() throws {
        let library = library()
        let folder = library.characterSheetFolder(characterNumber: valeria)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appendingPathComponent(".Valeria.pdf.icloud"))
        let sheet = try #require(library.characterSheet(characterNumber: valeria))
        #expect(sheet.name == "Valeria.pdf")
    }

    @Test(arguments: [
        ("https://pathbuilder2e.com/launch.html?build=123", "Pathbuilder"),
        ("https://app.demiplane.com/nexus/pathfinder2e/character-sheet/abc", "Demiplane"),
        ("https://www.example.org/sheet", "example.org")
    ])
    func aLinkIsNamedByItsSite(link: String, site: String) throws {
        #expect(CharacterSheetSite.name(of: try #require(URL(string: link))) == site)
    }

    // MARK: - The store

    @Test func attachingAFileTakesTheLinksPlace() async throws {
        let store = await store(AccountBox())
        store.update(valeria) { $0.characterSheetLink = "https://pathbuilder2e.com/launch.html?build=1" }
        #expect(store.attachCharacterSheet(json, named: "valeria.json", characterNumber: valeria))
        #expect(store.settings(for: valeria).characterSheetLink.isEmpty)
        #expect(store.characterSheetFiles[valeria]?.kind == .foundryExport)
    }

    @Test func aLinkTakesTheFilesPlace() async throws {
        let library = library()
        let store = await store(AccountBox(), library: library)
        store.attachCharacterSheet(pdf, named: "Valeria.pdf", characterNumber: valeria)
        store.useCharacterSheetLink("https://app.demiplane.com/x", characterNumber: valeria)
        #expect(store.characterSheetFiles[valeria] == nil)
        #expect(library.characterSheet(characterNumber: valeria) == nil)
        #expect(store.settings(for: valeria).characterSheetLink == "https://app.demiplane.com/x")
    }

    @Test func aFileAddedOnAnotherDeviceIsFound() async throws {
        let library = library()
        let store = await store(AccountBox(), library: library)
        try library.saveCharacterSheet(pdf, named: "Valeria.pdf", characterNumber: valeria)
        store.locateChronicleFiles()
        #expect(store.characterSheetFiles[valeria]?.name == "Valeria.pdf")
        #expect(store.removeCharacterSheet(characterNumber: valeria))
        #expect(store.characterSheetFiles[valeria] == nil)
    }

    @Test func aFileOfAnotherKindShowsAnError() async throws {
        let store = await store(AccountBox())
        #expect(!store.attachCharacterSheet(pdf, named: "Valeria.txt", characterNumber: valeria))
        #expect(store.errorMessage?.contains("neither a PDF nor a Foundry export") == true)
    }
}
