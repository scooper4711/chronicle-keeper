import Foundation
import RecordFiles
import Testing

@Suite struct BackupFileTests {
    private func read(_ text: String) throws -> BackupFile {
        try BackupFile(table: try CSVTable(data: Data(text.utf8)))
    }

    @Test func itComesBackAsItWas() throws {
        let file = BackupFile(
            version: "1.7.0", saved: Date(timeIntervalSince1970: 1_790_000_000),
            counts: BackupFile.Counts(characters: 2, sessions: 1234, purchases: 0, files: 7))
        #expect(try BackupFile(table: try CSVTable(data: file.data)) == file)
    }

    @Test func aNewerFormatIsRefused() {
        let newer = BackupFile.currentFormat + 1
        #expect(throws: BackupFile.Failure.newerFormat(newer)) { try read("Format,Version\n\(newer),9.0.0\n") }
    }

    @Test(arguments: ["Format,Version\n,1.7.0\n", "Version\n1.7.0\n", "Format\nnew\n", "Format\n0\n", "Format\n"])
    func aFileWithoutAFormatIsRefused(text: String) {
        #expect(throws: BackupFile.Failure.noFormat) { try read(text) }
    }

    @Test func aColumnFromALaterVersionDoesNoHarm() throws {
        let file = try read("Format,Mood,Characters\n1,good,2\n")
        #expect(file.format == 1)
        #expect(file.counts == nil)
    }
}
