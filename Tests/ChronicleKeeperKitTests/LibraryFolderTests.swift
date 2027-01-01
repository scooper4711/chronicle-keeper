import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

@Suite("The folder Show in Finder opens")
struct LibraryFolderTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("library-folder-tests-\(UUID().uuidString)", isDirectory: true)

    @Test func namesEachCharactersFolder() {
        let chronicles = ChronicleLibrary(folder: URL(fileURLWithPath: "/Chronicles"))
        let boons = BoonLibrary(folder: URL(fileURLWithPath: "/Boons"))
        #expect(chronicles.characterFolder(number: "123456-2001").path == "/Chronicles/123456-2001")
        #expect(boons.characterFolder(name: "A. Player").path == "/Boons/A. Player")
    }

    @Test func showsTheCharactersFolderWhenItExists() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ChronicleLibrary(folder: root)
        let own = library.characterFolder(number: "123456-2001")
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        #expect(library.folderToShow(own)?.standardizedFileURL == own.standardizedFileURL)
    }

    @Test func fallsBackToTheLibrarysFolder() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = BoonLibrary(folder: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let missing = library.characterFolder(name: "A. Player")
        #expect(library.folderToShow(missing)?.standardizedFileURL == root.standardizedFileURL)
    }

    @Test func showsNothingBeforeAnyFolderExists() {
        let library = ChronicleLibrary(folder: root)
        #expect(library.folderToShow(library.characterFolder(number: "123456-2001")) == nil)
    }

    @Test func aFileIsNoFolder() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let library = ChronicleLibrary(folder: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = library.characterFolder(number: "123456-2001")
        try Data("not a folder".utf8).write(to: file)
        #expect(library.folderToShow(file)?.standardizedFileURL == root.standardizedFileURL)
    }
}
