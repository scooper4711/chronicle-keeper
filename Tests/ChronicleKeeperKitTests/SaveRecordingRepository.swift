import Foundation
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A repository that keeps every settings save, for checking that none holds half a change: a stop after any of
/// them would leave the user's data as that save has it (#215).
final class SaveRecordingRepository: CharacterRepository, @unchecked Sendable {
    private let inner = InMemoryCharacterRepository()
    private let lock = NSLock()
    private var saves: [[String: CharacterSettings]] = []

    /// The settings of each save since the last `forget`, oldest first.
    var savedSettings: [[String: CharacterSettings]] { lock.withLock { saves } }

    func forget() { lock.withLock { saves = [] } }

    func saveSettings(_ settings: [String: CharacterSettings]) throws {
        lock.withLock { saves.append(settings) }
        try inner.saveSettings(settings)
    }

    func loadSettings() throws -> [String: CharacterSettings] { try inner.loadSettings() }
    func loadSnapshot() throws -> AccountSnapshot? { try inner.loadSnapshot() }
    func saveSnapshot(_ snapshot: AccountSnapshot) throws { try inner.saveSnapshot(snapshot) }
    func deleteSnapshot() throws { try inner.deleteSnapshot() }
    func loadRewardCatalog() throws -> RewardCatalog? { try inner.loadRewardCatalog() }
    func saveRewardCatalog(_ catalog: RewardCatalog) throws { try inner.saveRewardCatalog(catalog) }
    func loadCard() throws -> Data? { try inner.loadCard() }
    func saveCard(_ pdf: Data) throws { try inner.saveCard(pdf) }
    var folder: URL? { inner.folder }
}
