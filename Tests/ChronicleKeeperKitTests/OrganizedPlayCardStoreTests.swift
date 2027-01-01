import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// Hands out the same PDF each time, or nothing.
private struct FixedCardSource: OrganizedPlayCardSource {
    let pdf: Data?

    func cardPDF(from _: OrganizedPlayCardLink) async throws -> Data? { pdf }
}

/// Ends the download the way a sign-in does when the user signs in anew meanwhile.
private struct CanceledCardSource: OrganizedPlayCardSource {
    func cardPDF(from _: OrganizedPlayCardLink) async throws -> Data? { throw CancellationError() }
}

@MainActor
struct OrganizedPlayCardStoreTests {
    private func store(repository: CharacterRepository, hasCard: Bool = true) -> CharacterStore {
        var snapshot = SnapshotFactory.snapshot()
        snapshot.card = hasCard
            ? OrganizedPlayCardLink(title: "Venture-Captain", downloadURL: URL(fileURLWithPath: "/card.pdf")) : nil
        let fetched = snapshot
        return CharacterStore(repository: repository) { fetched }
    }

    @Test func aRefreshKeepsTheTrimmedCard() async throws {
        let repository = InMemoryCharacterRepository()
        let store = store(repository: repository)
        let pdf = try letterPageWithCard(ink: CGRect(x: 63, y: 640, width: 252, height: 135))
        store.useCardSource(FixedCardSource(pdf: pdf))
        await store.refresh()
        let card = try #require(store.cardPDF)
        #expect(card != pdf)
        #expect(try repository.loadCard() == card)
        #expect(store.cardTitle == "Venture-Captain")
    }

    /// Titles change ("Venture-Agent" to "Venture-Captain"), so a refresh fetches the card again even with one saved.
    @Test func aRefreshReplacesACardKeptBefore() async throws {
        let repository = InMemoryCharacterRepository()
        try repository.saveCard(Data("%PDF kept".utf8))
        let store = store(repository: repository)
        store.load()
        let pdf = try letterPageWithCard(ink: CGRect(x: 63, y: 640, width: 252, height: 135))
        store.useCardSource(FixedCardSource(pdf: pdf))
        await store.refresh()
        #expect(store.cardPDF != Data("%PDF kept".utf8))
        #expect(try repository.loadCard() == store.cardPDF)
    }

    @Test func aCardKeptBeforeStaysWhenTheSiteHandsOverNone() async throws {
        let repository = InMemoryCharacterRepository()
        try repository.saveCard(Data("%PDF kept".utf8))
        let store = store(repository: repository)
        store.load()
        store.useCardSource(FixedCardSource(pdf: nil))
        await store.refresh()
        #expect(store.cardPDF == Data("%PDF kept".utf8))
    }

    @Test func aCardCanceledByANewSignInSaysNothing() async throws {
        let store = store(repository: InMemoryCharacterRepository())
        store.useCardSource(CanceledCardSource())
        await store.refresh()
        #expect(store.cardPDF == nil)
        #expect(store.errorMessage == nil)
    }

    @Test func aSummaryWithoutTheButtonAsksForNoCard() async throws {
        let store = store(repository: InMemoryCharacterRepository(), hasCard: false)
        store.useCardSource(FixedCardSource(pdf: Data("%PDF".utf8)))
        await store.refresh()
        #expect(store.cardPDF == nil)
    }

    @Test func signingOutForgetsTheCard() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("card-\(UUID().uuidString)")
        let repository = FileCharacterRepository(folder: folder)
        let store = store(repository: repository)
        store.useCardSource(FixedCardSource(pdf: Data("%PDF card".utf8)))
        await store.refresh()
        #expect(try repository.loadCard() == Data("%PDF card".utf8))
        store.signOut()
        #expect(store.cardPDF == nil)
        #expect(try repository.loadCard() == nil)
        #expect(try repository.loadSnapshot() == nil)
    }
}

/// Signs the store out while it is asked for the card, as a user can while a refresh downloads it.
private final class SigningOutCardSource: OrganizedPlayCardSource, @unchecked Sendable {
    weak var store: CharacterStore?

    func cardPDF(from _: OrganizedPlayCardLink) async throws -> Data? {
        await MainActor.run { store?.signOut() }
        return Data("%PDF card".utf8)
    }
}

/// Holds the store a fetch signs out, which exists only once the fetch is given to it.
private final class StoreBox: @unchecked Sendable {
    weak var store: CharacterStore?
}

@MainActor
struct SignOutDuringRefreshTests {
    private func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("sign-out-\(UUID().uuidString)")
    }

    @Test func aCardThatArrivesAfterSigningOutIsNotKept() async throws {
        let repository = FileCharacterRepository(folder: folder())
        var snapshot = SnapshotFactory.snapshot()
        snapshot.card = OrganizedPlayCardLink(title: "Organized Play", downloadURL: URL(fileURLWithPath: "/card.pdf"))
        let fetched = snapshot
        let store = CharacterStore(repository: repository) { fetched }
        let source = SigningOutCardSource()
        source.store = store
        store.useCardSource(source)
        await store.refresh()
        #expect(store.cardPDF == nil)
        #expect(try repository.loadCard() == nil)
        #expect(try repository.loadSnapshot() == nil)
    }

    @Test func anAccountReadWhileSigningOutIsNotSaved() async throws {
        let repository = FileCharacterRepository(folder: folder())
        let box = StoreBox()
        let store = CharacterStore(repository: repository) {
            await MainActor.run { box.store?.signOut() }
            return SnapshotFactory.snapshot()
        }
        box.store = store
        await store.refresh()
        #expect(try repository.loadSnapshot() == nil)
        #expect(store.roster.characters.isEmpty)
        #expect(store.lastRefresh == nil)
    }
}
