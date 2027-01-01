import ChronicleKeeperKit
import Foundation

/// Where the app keeps what it has read from the site and what the user has added to it.
public protocol CharacterRepository: Sendable {
    /// The last refresh, or nil before the first one.
    func loadSnapshot() throws -> AccountSnapshot?
    func saveSnapshot(_ snapshot: AccountSnapshot) throws
    /// The user's data keyed by character number; empty before the user has changed anything.
    func loadSettings() throws -> [String: CharacterSettings]
    func saveSettings(_ settings: [String: CharacterSettings]) throws
    /// Forgets the site data, as when signing out. The user's own data stays, and so do the reward lists, which
    /// hold nothing of the account.
    func deleteSnapshot() throws
    /// The free reward lists as last read, or nil before the first reading.
    func loadRewardCatalog() throws -> RewardCatalog?
    func saveRewardCatalog(_ catalog: RewardCatalog) throws
    /// The player's Organized Play ID card, trimmed, or nil before the first refresh that read one. It is site data:
    /// `deleteSnapshot` forgets it too.
    func loadCard() throws -> Data?
    func saveCard(_ pdf: Data) throws
    /// The folder the files are in; nil for a repository that keeps nothing on disk.
    var folder: URL? { get }
}

/// What went wrong reading or writing the app's files.
public struct RepositoryError: Error, Equatable, LocalizedError {
    public let operation: String
    public let failure: String

    public var errorDescription: String? { "\(operation) failed: \(failure)" }
}

/// Keeps files in one folder: `account.json` and the ID card's `card.pdf` (site data, replaced on every refresh), and
/// `settings.json` and `wealth.json` (user data), so a refresh never touches the user's edits. The ledger has a file
/// of its own so an older version, which rewrites `settings.json` with only the fields it knows, leaves it alone.
public struct FileCharacterRepository: CharacterRepository {
    public let directory: URL
    public var folder: URL? { directory }

    public init(folder: URL) {
        directory = folder
    }

    /// `Application Support/Chronicle Keeper`, which is inside the app container on iPad.
    public static func standard() throws -> FileCharacterRepository {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return FileCharacterRepository(folder: support.appendingPathComponent("Chronicle Keeper", isDirectory: true))
    }

    public func loadSnapshot() throws -> AccountSnapshot? {
        try read(AccountSnapshot.self, from: "account.json", operation: "Loading the saved account")
    }

    public func saveSnapshot(_ snapshot: AccountSnapshot) throws {
        try write(snapshot, to: "account.json", operation: "Saving the account")
    }

    public func loadSettings() throws -> [String: CharacterSettings] {
        var settings = try read([String: CharacterSettings].self, from: "settings.json",
                                operation: "Loading your settings") ?? [:]
        let wealth = try read([String: CharacterWealth].self, from: "wealth.json",
                              operation: "Loading your gold and purchases") ?? [:]
        for (number, ledger) in wealth { settings[number, default: CharacterSettings()].wealth = ledger }
        return settings
    }

    public func saveSettings(_ settings: [String: CharacterSettings]) throws {
        let wealth = settings.compactMapValues { $0.wealth.isEmpty ? nil : $0.wealth }
        try write(wealth, to: "wealth.json", operation: "Saving your gold and purchases")
        try write(settings, to: "settings.json", operation: "Saving your settings")
    }

    public func loadRewardCatalog() throws -> RewardCatalog? {
        try read(RewardCatalog.self, from: "rewards.json", operation: "Loading the reward lists")
    }

    public func saveRewardCatalog(_ catalog: RewardCatalog) throws {
        try write(catalog, to: "rewards.json", operation: "Saving the reward lists")
    }

    public func loadCard() throws -> Data? {
        let file = directory.appendingPathComponent(Self.cardFile)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do { return try Data(contentsOf: file) } catch {
            throw RepositoryError(operation: "Loading your ID card", failure: error.localizedDescription)
        }
    }

    public func saveCard(_ pdf: Data) throws {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try pdf.write(to: directory.appendingPathComponent(Self.cardFile), options: .atomic)
        } catch {
            throw RepositoryError(operation: "Saving your ID card", failure: error.localizedDescription)
        }
    }

    /// Removes every file of site data it can, then reports the first it couldn't: one stuck file mustn't keep the
    /// card, with the player's name and email address, behind.
    public func deleteSnapshot() throws {
        var failure: Error?
        for name in ["account.json", Self.cardFile] {
            let file = directory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: file.path) else { continue }
            do { try FileManager.default.removeItem(at: file) } catch { failure = failure ?? error }
        }
        if let failure {
            throw RepositoryError(operation: "Forgetting the account", failure: failure.localizedDescription)
        }
    }

    private static let cardFile = "card.pdf"

    private func read<Value: Decodable>(_ type: Value.Type, from name: String, operation: String) throws -> Value? {
        let file = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            return try Self.decoder.decode(type, from: Data(contentsOf: file))
        } catch {
            throw RepositoryError(operation: operation, failure: error.localizedDescription)
        }
    }

    private func write<Value: Encodable>(_ value: Value, to name: String, operation: String) throws {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Self.encoder.encode(value).write(to: directory.appendingPathComponent(name), options: .atomic)
        } catch {
            throw RepositoryError(operation: operation, failure: error.localizedDescription)
        }
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Keeps everything in memory. Used by demo mode and by tests.
/// `@unchecked Sendable`: the values are guarded by `lock`.
public final class InMemoryCharacterRepository: CharacterRepository, @unchecked Sendable {
    private let lock = NSLock()
    private var snapshot: AccountSnapshot?
    private var settings: [String: CharacterSettings]
    private var rewards: RewardCatalog?
    private var card: Data?

    /// A repository holding these settings to start with, as the demo account's ledgers.
    public init(settings: [String: CharacterSettings] = [:]) {
        self.settings = settings
    }

    public func loadSnapshot() throws -> AccountSnapshot? { lock.withLock { snapshot } }
    public func saveSnapshot(_ snapshot: AccountSnapshot) throws { lock.withLock { self.snapshot = snapshot } }
    public func loadSettings() throws -> [String: CharacterSettings] { lock.withLock { settings } }
    public func saveSettings(_ settings: [String: CharacterSettings]) throws {
        lock.withLock { self.settings = settings }
    }
    public func deleteSnapshot() throws {
        lock.withLock {
            snapshot = nil
            card = nil
        }
    }
    public func loadRewardCatalog() throws -> RewardCatalog? { lock.withLock { rewards } }
    public func saveRewardCatalog(_ catalog: RewardCatalog) throws { lock.withLock { rewards = catalog } }
    public func loadCard() throws -> Data? { lock.withLock { card } }
    public func saveCard(_ pdf: Data) throws { lock.withLock { card = pdf } }
    public var folder: URL? { nil }
}
