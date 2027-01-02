import CryptoKit
import Foundation

/// A file the player chose for an import.
public struct ImportFile: Sendable {
    /// For showing only: what a file is, its headings say.
    public let name: String
    public let data: Data
    /// Names the file by what is in it. So an answer never applies to a file that was changed since, and what a line
    /// adds has the same ID on every device and each time the preview is made.
    public let id: String

    public init(name: String, data: Data) {
        self.name = name
        self.data = data
        id = SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    /// The ID of what one of its lines adds. With the zeros in front, IDs sort as the lines do.
    static func id(ofLine number: Int, in file: String) -> String {
        "import-\(file)-" + String(format: "%07d", number)
    }
}

/// How much one import takes, the same as in Chronicle Keeper for Android.
public enum ImportLimits {
    public static let files = 50
    public static let bytesPerFile = 4_000_000
    public static let bytesTogether = 20_000_000
    /// The most lines of one file for a character, and the most purchases or sessions a character has afterward. Nobody
    /// comes near it. Sums of money stay far from overflowing (`Money.largestAmount` holds for one amount only). With
    /// names of an ordinary length, 2,000 purchases take about half of what the character's record in iCloud has room
    /// for. Long ones can take more, so the record's own size is checked before it is written.
    public static let perCharacter = 2_000

    /// Why none of the files is read.
    public enum Refusal: Hashable, Codable, Sendable {
        case tooManyFiles(count: Int, limit: Int)
        case fileTooLarge(name: String, limit: Int)
        case tooLargeTogether(limit: Int)
    }

    /// Call it with the sizes the file system gives, before a file is read.
    public static func refusal(ofSizes files: [(name: String, bytes: Int)]) -> Refusal? {
        if files.count > Self.files { return .tooManyFiles(count: files.count, limit: Self.files) }
        if let large = files.first(where: { $0.bytes > bytesPerFile }) {
            return .fileTooLarge(name: large.name, limit: bytesPerFile)
        }
        return files.map(\.bytes).reduce(0, +) > bytesTogether ? .tooLargeTogether(limit: bytesTogether) : nil
    }
}
