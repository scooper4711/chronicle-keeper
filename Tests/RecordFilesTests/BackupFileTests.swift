import Foundation
import RecordFiles
import Testing

@Suite struct BackupFileTests {
    private func read(_ text: String) throws -> BackupFile {
        try BackupFile(table: try CSVTable(data: Data(text.utf8)))
    }

    @Test func itComesBackAsItWas() throws {
        let file = BackupFile(version: "1.7.0", made: Date(timeIntervalSince1970: 1_790_000_000))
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
        #expect(try read("Format,Mood\n1,good\n").format == 1)
    }
}
