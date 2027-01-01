import ChronicleKeeperAccount
import ChronicleKeeperKit
import CloudKit
import Foundation
import TablesideSyncTestSupport
import Testing

/// Our file in `Resources/CloudKit` says what the app writes to iCloud. A type or field that iCloud's Production
/// database doesn't have never syncs, so the file is compared with it before an upload.
struct CloudKitSchemaTests {
    private static let root = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The comparison sees only the fields the sample sets, so the sample has a portrait, the one field a record can
    /// do without.
    @Test func theSchemaFileHoldsWhatTheAppWrites() throws {
        let recordID = SettingsRecord.recordID(for: "123456-2001")
        let record = CKRecord(recordType: SettingsRecord.recordType, recordID: recordID)
        try SettingsRecord.fill(record, with: CharacterSettings(), portraitFile: URL(filePath: "/portrait.png"))
        let file = Self.root.appending(path: "Resources/CloudKit/iCloud.io.github.scooper4711.ChronicleKeeper.ckdb")
        #expect(try CloudKitSchema(contentsOf: file) == CloudKitSchema(describing: [record]))
    }

    /// Another file that makes records may bring a type the test above doesn't cover.
    @Test func onlyTheSyncCoreMakesRecords() throws {
        let files = try CloudKitSchema.filesMakingRecords(in: Self.root.appending(path: "Sources"))
        #expect(files == ["SettingsSyncCore.swift"])
    }
}
