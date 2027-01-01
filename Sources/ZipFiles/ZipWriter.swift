import Foundation
import ZIPFoundation

/// Makes a zip archive. Files go in piece by piece, so a hundred PDFs never have to fit in memory at once.
public enum ZipWriter {
    public enum Contents: Sendable {
        case data(Data)
        case file(URL)
    }

    public struct Item: Sendable {
        /// Its place in the archive, such as "sheets/1.pdf".
        public let path: String
        public let contents: Contents

        public init(path: String, contents: Contents) {
            self.path = path
            self.contents = contents
        }
    }

    public enum Failure: Error, Hashable, Sendable {
        case unsafePath(String)
        case samePathTwice(String)
    }

    /// Writes the archive, which only appears once it is complete. One that is there already stays, and it throws.
    public static func write(_ items: [Item], to url: URL) throws {
        try check(items)
        let staging = url.deletingLastPathComponent().appending(path: ".packing-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: staging) }
        try pack(items, to: staging)
        try FileManager.default.moveItem(at: staging, to: url)
    }

    private static func check(_ items: [Item]) throws {
        var paths: Set<String> = []
        for item in items {
            guard ZipPath.isSafe(item.path) else { throw Failure.unsafePath(item.path) }
            guard paths.insert(ZipPath.onDisk(item.path)).inserted else { throw Failure.samePathTwice(item.path) }
        }
    }

    /// In a function of its own, as the archive's file is only closed when the archive goes away.
    private static func pack(_ items: [Item], to url: URL) throws {
        let archive = try Archive(url: url, accessMode: .create)
        for item in items {
            switch item.contents {
            case .file(let file):
                // PDFs and pictures are compressed already.
                try archive.addEntry(with: item.path, fileURL: file, compressionMethod: .none)
            case .data(let data):
                try archive.addEntry(
                    with: item.path, type: .file, uncompressedSize: Int64(data.count), compressionMethod: .deflate
                ) { position, size in
                    let start = data.startIndex + Int(position)
                    return data.subdata(in: start..<(start + size))
                }
            }
        }
    }
}
