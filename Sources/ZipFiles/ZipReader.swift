import Foundation
import ZIPFoundation

/// Unpacks a zip archive that may come from a stranger. All of it or nothing: what it refuses stops the whole archive
/// with a reason, and a folder only appears once everything is in it.
public struct ZipReader: Sendable {
    /// The most an archive may hold, as one of a few kilobytes can unpack to fill a disk.
    public struct Limits: Hashable, Sendable {
        public let entries: Int
        public let bytesPerFile: Int
        public let bytesInAll: Int

        public init(entries: Int, bytesPerFile: Int, bytesInAll: Int) {
            self.entries = entries
            self.bytesPerFile = bytesPerFile
            self.bytesInAll = bytesInAll
        }
    }

    public enum Failure: Error, Hashable, Sendable {
        case notAnArchive
        /// Its list of files or one of its files isn't what was packed.
        case damaged
        case tooManyEntries
        case tooLarge(path: String)
        /// A path that leads out of the folder, or that no folder can hold.
        case unsafePath(String)
        /// A link to another place on the disk.
        case link(path: String)
        case sameFileTwice(path: String)
        case folderExists
    }

    private let limits: Limits

    public init(limits: Limits) {
        self.limits = limits
    }

    /// Unpacks `archive` as the new folder `folder`.
    public func unpack(_ archive: URL, to folder: URL) throws {
        guard !FileManager.default.fileExists(atPath: folder.path) else { throw Failure.folderExists }
        let staging = folder.deletingLastPathComponent().appending(path: ".unpacking-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: staging) }
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try unpackEntries(of: archive, to: staging)
        try FileManager.default.moveItem(at: staging, to: folder)
    }

    private func unpackEntries(of url: URL, to folder: URL) throws {
        guard let stated = try ZipEnding.entryCount(of: url), let archive = try? Archive(url: url, accessMode: .read)
        else { throw Failure.notAnArchive }
        guard stated <= limits.entries else { throw Failure.tooManyEntries }
        let entries = Array(archive)
        // ZIPFoundation ends its list at the first entry it can't read, without a word.
        guard entries.count == stated else { throw Failure.damaged }
        try check(entries)
        var bytesLeft = limits.bytesInAll
        for entry in entries where entry.type == .file {
            bytesLeft -= try unpack(entry, of: archive, to: folder, atMost: min(bytesLeft, limits.bytesPerFile))
        }
    }

    /// Before anything is written.
    private func check(_ entries: [Entry]) throws {
        var paths: Set<String> = []
        for entry in entries {
            guard entry.type != .symlink else { throw Failure.link(path: entry.path) }
            guard ZipPath.isSafe(entry.path, isFolder: entry.type == .directory) else {
                throw Failure.unsafePath(entry.path)
            }
            guard paths.insert(ZipPath.onDisk(entry.path)).inserted else {
                throw Failure.sameFileTwice(path: entry.path)
            }
        }
    }

    /// Unpacks one file and gives its size. The size that the archive states is the archive's own word, so the bytes
    /// are counted as they come.
    private func unpack(_ entry: Entry, of archive: Archive, to folder: URL, atMost limit: Int) throws -> Int {
        let file = folder.appending(path: entry.path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: file, options: .withoutOverwriting)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        var size = 0
        // The limit and a full disk have errors of their own. Every other one is about the archive.
        var ownError: (any Error)?
        let checksum = try? archive.extract(entry) { chunk in
            do {
                size += chunk.count
                guard size <= limit else { throw Failure.tooLarge(path: entry.path) }
                try handle.write(contentsOf: chunk)
            } catch {
                ownError = error
                throw error
            }
        }
        if let ownError { throw ownError }
        guard checksum == entry.checksum, UInt64(size) == entry.uncompressedSize else { throw Failure.damaged }
        return size
    }
}

/// The rules for a file's path in an archive, for reading and for writing one.
enum ZipPath {
    private static let longest = 1000

    static func isSafe(_ path: String, isFolder: Bool = false) -> Bool {
        let plain = isFolder && path.hasSuffix("/") ? String(path.dropLast()) : path
        let names = plain.split(separator: "/", omittingEmptySubsequences: false)
        return path.utf8.count <= longest
            && names.allSatisfy { !["", ".", ".."].contains($0) && $0.utf8.count <= Int(NAME_MAX) }
            && !path.unicodeScalars.contains { $0 == "\\" || $0.properties.generalCategory == .control }
    }

    /// Two paths that a Mac's disk takes for the same file are equal here.
    static func onDisk(_ path: String) -> String {
        let plain = path.hasSuffix("/") ? String(path.dropLast()) : path
        return plain.precomposedStringWithCanonicalMapping.lowercased()
    }
}

/// The record at the end of every zip archive.
private enum ZipEnding {
    private static let signature = Data([0x50, 0x4B, 0x05, 0x06])
    private static let size = 22
    private static let longestComment = 65_535

    /// How many entries the archive says it has; nil when it has no such record, so that it isn't a zip archive.
    static func entryCount(of url: URL) throws -> Int? {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let end = try handle.seekToEnd()
        try handle.seek(toOffset: end - min(end, UInt64(size + longestComment)))
        let tail = try handle.readToEnd() ?? Data()
        guard let start = tail.range(of: signature, options: .backwards)?.lowerBound, tail.endIndex - start >= size
        else { return nil }
        return Int(tail[start + 10]) | Int(tail[start + 11]) << 8
    }
}
