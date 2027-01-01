import ChronicleKeeperKit
import Foundation

/// The folders beside the tables in a backup's archive. Inside them every file lies as in the app's own folders:
/// "Chronicles/123456-2001/1234#1.pdf", "Chronicles/Pending/123456-2001/<id>.pdf",
/// "Chronicles/123456-2001/Character Sheet/<name>", "Portraits/<name>.png" and "Boons/<character>/<boon>.pdf".
public enum BackupFolder: String, CaseIterable, Sendable {
    case chronicles = "Chronicles", portraits = "Portraits", boons = "Boons"

    /// Whether a name from a file leads to a place below its folder and nowhere else. The app makes a path of it, and
    /// moves or deletes what is there, so a stranger's file mustn't be able to say "../".
    static func isSafe(_ name: String, parts: Int) -> Bool {
        let names = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        return names.count == parts && names.allSatisfy { DocumentFileName.of($0) == $0 }
            && !name.unicodeScalars.contains { $0 == "\\" || $0.properties.generalCategory == .control }
    }
}
