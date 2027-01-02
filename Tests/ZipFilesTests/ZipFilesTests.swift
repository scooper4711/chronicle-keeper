import Foundation
import Testing
import ZipFiles
import ZIPFoundation

/// Archives that are what they say, and archives that aren't.
@Suite final class ZipFilesTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "ZipFilesTests-\(UUID().uuidString)")
    private var archive: URL { folder.appending(path: "a.zip") }
    private var unpacked: URL { folder.appending(path: "unpacked") }
    private static let limits = ZipReader.Limits(entries: 10, bytesPerFile: 1_000_000, bytesInAll: 1_500_000)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func write(_ files: [String: Data]) throws {
        try ZipWriter.write(files.map { ZipWriter.Item(path: $0.key, contents: .data($0.value)) }, to: archive)
    }

    /// An archive as another program could make it, with none of our checks.
    private func makeStrange(_ path: String, _ data: Data = Data("x".utf8), type: Entry.EntryType = .file) throws {
        let mode: Archive.AccessMode = FileManager.default.fileExists(atPath: archive.path) ? .update : .create
        let strange = try Archive(url: archive, accessMode: mode)
        try strange.addEntry(with: path, type: type, uncompressedSize: Int64(data.count)) { position, size in
            data.subdata(in: Int(position)..<(Int(position) + size))
        }
    }

    private func unpack(_ limits: ZipReader.Limits = limits) throws {
        try ZipReader(limits: limits).unpack(archive, to: unpacked)
    }

    /// Nothing may be left of an archive that was refused.
    private func expectRefusal(
        _ failure: ZipReader.Failure, _ limits: ZipReader.Limits = limits, _ location: SourceLocation = #_sourceLocation
    ) throws {
        #expect(throws: failure, sourceLocation: location) { try unpack(limits) }
        let left = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        #expect(Set(left).isSubset(of: ["a.zip"]), sourceLocation: location)
    }

    /// Changes the archive's bytes at the last place where `signature` stands.
    private func change(at offset: Int, after signature: [UInt8], to bytes: [UInt8]) throws {
        var data = try Data(contentsOf: archive)
        let start = try #require(data.range(of: Data(signature), options: .backwards)?.lowerBound) + offset
        data.replaceSubrange(start..<(start + bytes.count), with: bytes)
        try data.write(to: archive)
    }

    private let listEntry: [UInt8] = [0x50, 0x4B, 0x01, 0x02]

    // MARK: - Honest archives

    @Test func whatGoesInComesOut() throws {
        let pdf = folder.appending(path: "sheet.pdf")
        let bytes = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        try bytes.write(to: pdf)
        try ZipWriter.write([
            .init(path: "purchases.csv", contents: .data(Data("Item\nRope\n".utf8))),
            .init(path: "sheets/Łucja 1.pdf", contents: .file(pdf)), .init(path: "empty.csv", contents: .data(Data()))
        ], to: archive)
        try unpack()
        #expect(try Data(contentsOf: unpacked.appending(path: "purchases.csv")) == Data("Item\nRope\n".utf8))
        #expect(try Data(contentsOf: unpacked.appending(path: "sheets/Łucja 1.pdf")) == bytes)
        #expect(try Data(contentsOf: unpacked.appending(path: "empty.csv")).isEmpty)
    }

    @Test func foldersInTheListAreFine() throws {
        try makeStrange("sheets/", Data(), type: .directory)
        try makeStrange("sheets/1.pdf")
        try unpack()
        #expect(try Data(contentsOf: unpacked.appending(path: "sheets/1.pdf")) == Data("x".utf8))
    }

    @Test func nothingThatIsThereIsOverwritten() throws {
        try write(["a": Data("new".utf8)])
        #expect(throws: (any Error).self) { try write(["a": Data("newer".utf8)]) }
        try unpack()
        #expect(throws: ZipReader.Failure.folderExists) { try unpack() }
        #expect(try Data(contentsOf: unpacked.appending(path: "a")) == Data("new".utf8))
    }

    @Test func anUnsafePathIsNeverWritten() {
        #expect(throws: ZipWriter.Failure.unsafePath("../a")) { try write(["../a": Data()]) }
        #expect(throws: ZipWriter.Failure.self) { try write(["A": Data(), "a": Data()]) }
    }

    // MARK: - Strange archives

    @Test(arguments: [
        "../out", "a/../../out", "/etc/out", "a//b", "./a", "a\\b", "a\nb", String(repeating: "n", count: 300)
    ])
    func aPathThatLeadsAwayIsRefused(path: String) throws {
        try makeStrange("fine")
        try makeStrange(path)
        try expectRefusal(.unsafePath(path))
    }

    /// A percent sign in a name is only a percent sign, never the code of a slash or a point.
    @Test(arguments: ["%2e%2e/out", "a%2Fb", "%2E%2E%2Fout"])
    func aCodedPathIsAPlainName(path: String) throws {
        try makeStrange(path)
        try unpack()
        let names = try FileManager.default.subpathsOfDirectory(atPath: unpacked.path(percentEncoded: false))
        #expect(names.contains(path))
        let beside = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
        #expect(!beside.contains("out"))
    }

    @Test func aLinkIsRefused() throws {
        try makeStrange("link", Data("/etc".utf8), type: .symlink)
        try expectRefusal(.link(path: "link"))
    }

    @Test func twoPathsOfOneFileAreRefused() throws {
        try makeStrange("Sheet.pdf")
        try makeStrange("sheet.pdf")
        try expectRefusal(.sameFileTwice(path: "sheet.pdf"))
    }

    @Test func tooMuchIsRefused() throws {
        try write(["a": Data(count: 900_000), "b": Data(count: 900_000)])
        #expect(try Data(contentsOf: archive).count < 10_000)
        #expect(throws: ZipReader.Failure.self) { try unpack() }
        try expectRefusal(.tooManyEntries, .init(entries: 1, bytesPerFile: .max, bytesInAll: .max))
        try unpack(.init(entries: 2, bytesPerFile: 900_000, bytesInAll: 1_800_000))
    }

    /// The size in the list says 5 bytes, and 2 million come out.
    @Test func aFalseSizeDoesNotGetPastTheLimit() throws {
        try write(["a": Data(count: 2_000_000)])
        try change(at: 24, after: listEntry, to: [5, 0, 0, 0])
        try expectRefusal(.tooLarge(path: "a"))
    }

    @Test func aFalseSizeWithinTheLimitIsDamage() throws {
        try write(["a": Data(count: 1_000)])
        try change(at: 24, after: listEntry, to: [5, 0, 0, 0])
        try expectRefusal(.damaged)
    }

    @Test func aChangedFileIsDamage() throws {
        try write(["a": Data("Rope".utf8)])
        try change(at: 16, after: listEntry, to: [1, 2, 3, 4])
        try expectRefusal(.damaged)
    }

    /// ZIPFoundation alone would unpack the first file and say nothing of the second.
    @Test func aListThatBreaksOffIsDamage() throws {
        try makeStrange("first")
        try makeStrange("second")
        try change(at: 0, after: listEntry, to: [0, 0, 0, 0])
        try expectRefusal(.damaged)
    }

    @Test func anotherKindOfFileIsNoArchive() throws {
        try Data("Item,Price\nRope,1\n".utf8).write(to: archive)
        try expectRefusal(.notAnArchive)
        try Data().write(to: archive)
        try expectRefusal(.notAnArchive)
    }

    @Test func anArchiveCutShortIsRefused() throws {
        try write(["a": Data("Rope".utf8)])
        try Data(contentsOf: archive).dropLast(30).write(to: archive)
        try expectRefusal(.notAnArchive)
    }
}
