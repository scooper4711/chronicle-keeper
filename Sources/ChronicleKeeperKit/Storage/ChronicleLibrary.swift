import Foundation

/// The folder of chronicle sheet PDFs the user has attached to their own sessions: one folder per character number,
/// one PDF per session, keyed by event and session number. Neither has the character's name in it, as the player can
/// rename a character on paizo.com: a refresh or a rename never loses the link. Unlike boons, these
/// never come from paizo.com: the user attaches a PDF or photographs a paper sheet.
///
/// In a build with iCloud Documents it is `Chronicle Keeper/Chronicles` in the user's iCloud Drive, alongside
/// `Boons`, so it syncs the same way. Otherwise it is a `Chronicles` folder beside the app's other files, on this
/// device only.
public struct ChronicleLibrary: ICloudDocumentLibrary {
    public let folder: URL
    public let isInICloud: Bool

    public init(folder: URL, isInICloud: Bool = false) {
        self.folder = folder
        self.isInICloud = isInICloud
    }

    /// The iCloud Drive folder when this build and device have one, otherwise the local one. Looking up iCloud can
    /// take a while, so this runs away from the main actor.
    public static func standard(localFolder: URL) async -> ChronicleLibrary {
        let container = await Task.detached { FileManager.default.url(forUbiquityContainerIdentifier: nil) }.value
        guard let container else {
            return ChronicleLibrary(folder: localFolder.appendingPathComponent("Chronicles", isDirectory: true))
        }
        let chronicles = container.appendingPathComponent("Documents/Chronicles", isDirectory: true)
        return ChronicleLibrary(folder: chronicles, isInICloud: true)
    }

    /// The folder of one character's chronicle sheets.
    public func characterFolder(number: String) -> URL {
        folder.appendingPathComponent(DocumentFileName.of(number), isDirectory: true)
    }

    /// Where a session's chronicle PDF goes: "123456-2001/5235126#2.pdf". The sheet of a session paizo.com
    /// doesn't list yet waits in the pending folder (R1.14).
    public func fileURL(characterNumber: String, session: PlayedSession) -> URL {
        if let id = session.unreportedID {
            return pendingURL(Self.pendingFile(characterNumber: characterNumber, id: id))
        }
        return characterFolder(number: characterNumber)
            .appendingPathComponent(DocumentFileName.of(session.keyWithinCharacter) + ".pdf")
    }

    /// How an unreported sheet's PDF is named under the pending folder: "123456-2001/<id>". A reading keeps this
    /// name (`SheetReading.pendingFile`), so the file is found after the reading moved to its session.
    public static func pendingFile(characterNumber: String, id: String) -> String {
        "\(DocumentFileName.of(characterNumber))/\(DocumentFileName.of(id))"
    }

    /// Where a pending sheet's PDF is: "Pending/123456-2001/<id>.pdf".
    public func pendingURL(_ pendingFile: String) -> URL {
        folder.appendingPathComponent(Self.pendingFolder, isDirectory: true)
            .appendingPathComponent(pendingFile + ".pdf")
    }

    static let pendingFolder = "Pending"

    /// The sheets 1.0.0 filed by character name ("Name/5235126#2#Name.pdf"), by `PlayedSession.keyWithinCharacter`,
    /// so a sheet is found whatever the character was called when it was attached. One player has one character in
    /// a session, so the key alone tells whose it is.
    public func namedFiles() -> [String: URL] {
        var candidates: [String: [(folder: URL, name: String)]] = [:]
        // Built from `folder` rather than what listing it returns, which can resolve links ("/private/var").
        for characterFolder in contents(of: folder).map({ folder.appendingPathComponent($0.lastPathComponent) }) {
            for file in contents(of: characterFolder) {
                guard let (key, name) = Self.namedFile(file) else { continue }
                candidates[key, default: []].append((characterFolder, name))
            }
        }
        // iCloud names a conflicting copy "…#Name 2.pdf": the shortest name is the original, whichever is listed first.
        return candidates.compactMapValues { files in
            files.min { ($0.name.count, $0.name) < ($1.name.count, $1.name) }
                .map { $0.folder.appendingPathComponent($0.name) }
        }
    }

    /// The sheets filed in each character's folder ("123456-2001/5235126#2.pdf"), by file name without ".pdf",
    /// one for each folder that has one. The pending folder's sheets aren't among them.
    public func filedSheets() -> [String: [URL]] {
        var files: [String: [URL]] = [:]
        for characterFolder in contents(of: folder).map({ folder.appendingPathComponent($0.lastPathComponent) })
        where characterFolder.lastPathComponent != Self.pendingFolder {
            for file in contents(of: characterFolder) {
                guard let name = Self.pdfName(of: file), Self.isSessionFile(name) else { continue }
                let stem = String(name.dropLast(".pdf".count))
                files[stem, default: []].append(characterFolder.appendingPathComponent(name))
            }
        }
        return files
    }

    /// Moves a sheet 1.0.0 filed by name to where it goes now, and says where it is. One that isn't on this device
    /// yet stays where it is, as only iCloud can move it then; so does one that can't be moved.
    public func moveNamedFile(_ named: URL, to url: URL) -> URL {
        move(named, to: url)
    }

    /// Moves a pending sheet to its session's place once paizo.com lists the session (R1.15), and says where it
    /// is. One that iCloud hasn't brought to this device yet is asked for and stays pending until it has come.
    public func adopt(_ pending: URL, to url: URL) -> URL {
        if !isOnDevice(pending) { download(pending) }
        return move(pending, to: url)
    }

    private func move(_ file: URL, to url: URL) -> URL {
        guard isOnDevice(file) else { return file }
        do {
            try coordinatedMove(from: file, to: url)
        } catch {
            return file
        }
        removeIfEmpty(file.deletingLastPathComponent())
        return url
    }

    /// Writes a PDF, coordinated so iCloud sees a whole file.
    public func save(_ data: Data, to url: URL) throws {
        let operation = "Saving the chronicle \(url.deletingPathExtension().lastPathComponent)"
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try coordinatedWrite(data, to: url)
        } catch let error as RepositoryError {
            throw error
        } catch {
            throw RepositoryError(operation: operation, failure: error.localizedDescription)
        }
    }

    /// Removes a chronicle's PDF, if it has one.
    public func remove(at url: URL) throws {
        guard hasFile(at: url) else { return }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw RepositoryError(
                operation: "Removing the chronicle \(url.deletingPathExtension().lastPathComponent)",
                failure: error.localizedDescription)
        }
    }

    /// Moves a file, telling the coordinator it moved so iCloud keeps it as the same document, not a new one.
    private func coordinatedMove(from source: URL, to destination: URL) throws {
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        var coordinationError: NSError?
        var moveError: Error?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(
            writingItemAt: source, options: .forMoving, writingItemAt: destination, options: .forReplacing,
            error: &coordinationError
        ) { from, to in
            coordinator.item(at: from, willMoveTo: to)
            do {
                try FileManager.default.moveItem(at: from, to: to)
                coordinator.item(at: from, didMoveTo: to)
            } catch {
                moveError = error
            }
        }
        if let failure = coordinationError ?? moveError { throw failure }
    }

    /// Removes a folder a sheet was moved out of once nothing is left in it; one that can't be is left.
    private func removeIfEmpty(_ oldFolder: URL) {
        guard contents(of: oldFolder).isEmpty else { return }
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: oldFolder, options: .forDeleting, error: &coordinationError) {
            try? FileManager.default.removeItem(at: $0)
        }
    }

    /// A folder's files and folders, hidden ones (iCloud's placeholders) included; none when it can't be read.
    private func contents(of url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
    }

    /// A file named "event#session#name.pdf", or iCloud's ".event#session#name.pdf.icloud" for one, as the key and
    /// the PDF's own name.
    private static func namedFile(_ file: URL) -> (key: String, name: String)? {
        guard let name = pdfName(of: file) else { return nil }
        let parts = name.dropLast(".pdf".count).split(separator: "#", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        return ("\(parts[0])#\(parts[1])", name)
    }

    /// "5235126#2.pdf": a session's key, with no character's name after it as 1.0.0 filed them.
    private static func isSessionFile(_ name: String) -> Bool {
        name.split(separator: "#", omittingEmptySubsequences: false).count == 2
    }

    /// The PDF's own name, also for iCloud's ".name.pdf.icloud" placeholder of one; nil for any other file.
    private static func pdfName(of file: URL) -> String? {
        var name = file.lastPathComponent
        if name.hasPrefix("."), name.hasSuffix(".icloud") {
            name = String(name.dropFirst().dropLast(".icloud".count))
        }
        return name.hasSuffix(".pdf") ? name : nil
    }
}

/// A name that is safe as a file or folder name on the Mac, iPad and iPhone. Shared by `BoonLibrary` and
/// `ChronicleLibrary`, the two PDF libraries kept in the same iCloud Documents folder.
public enum DocumentFileName {
    static let longest = 120

    public static func of(_ name: String) -> String {
        let cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "File" : String(cleaned.prefix(longest))
    }

    /// `of(name)` for a file whose extension says what it is, unless cleaning or cutting would lose that extension
    /// (a name past 120 characters, " .pdf", "sheet.pdf/", #137): then the cleaned stem, cut so the extension
    /// fits, and the extension. A name `of` keeps whole is unchanged, so a file already saved keeps its name.
    public static func keepingExtension(_ name: String) -> String {
        let whole = of(name)
        let pathExtension = (name as NSString).pathExtension
        guard !pathExtension.isEmpty,
              (whole as NSString).pathExtension.lowercased() != pathExtension.lowercased() else { return whole }
        let stem = of((name as NSString).deletingPathExtension)
        return String(stem.prefix(max(0, longest - pathExtension.count - 1))) + "." + pathExtension
    }
}
