import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A session number paizo.com writes with commas ("1,234,567") read as 0 before #116, so what the user kept for it
/// is filed under "777#0". Once the number is read in full, it moves to the session's own key, in one clear case only.
@MainActor
struct NumberedSessionTests: UnreportedStoreTesting {
    private let oldKey = "777#0"
    private let newKey = "777#1234567"

    private func valerias(_ number: Int, title: String = "#6-05: Ashes Over Highhelm") -> PlayedSession {
        SessionFactory.session(title: title, sessionNumber: number, eventCode: "777")
    }

    /// Valeria's session as it read before #116, with a sheet, gold, a correction, a purchase bought after it and a
    /// purchase of Pip's linked to the sheet.
    private func storeBefore116(
        library: ChronicleLibrary, others: [PlayedSession] = []
    ) async throws -> (CharacterStore, AccountBox) {
        let old = valerias(0)
        let account = AccountBox(sessions: [SessionFactory.session(), old] + others)
        let store = await store(account, library: library)
        store.attachChronicle(pdf, to: old, characterNumber: valeria)
        store.keep(UnreportedFactory.reading(code: "6-05"), for: old, characterNumber: valeria)
        let valeriaRecord = try record(valeria, in: store)
        store.update(valeria) { settings in
            settings.wealth.earned[oldKey] = 900
            settings.setOverride(SessionOverride(track: .slow), for: old)
            var potion = Purchase(id: "potion", name: "Potion", unitPrice: 50)
            potion.boughtAfter = oldKey
            settings.wealth.add(potion)
        }
        store.update(pip) { settings in
            var wand = Purchase(id: "wand", name: "Wand", unitPrice: 300)
            wand.accessLink = AccessLink(session: old, of: valeriaRecord)
            settings.wealth.add(wand)
        }
        return (store, account)
    }

    /// paizo.com's list as #116 reads it: the long number in full.
    private func readInFull(_ account: AccountBox, _ sessions: [PlayedSession], in store: CharacterStore) async {
        account.replace([SessionFactory.session()] + sessions)
        await store.refresh()
    }

    @Test func everythingKeptMovesToTheFullNumber() async throws {
        let (store, account) = try await storeBefore116(library: library())
        await readInFull(account, [valerias(1_234_567)], in: store)
        let settings = store.settings(for: valeria)
        #expect(settings.wealth.sheetReadings[oldKey] == nil)
        #expect(settings.wealth.earned[oldKey] == nil)
        #expect(settings.wealth.sheetReadings[newKey]?.code == "6-05")
        #expect(settings.wealth.earned[newKey] == 900)
        #expect(settings.override(for: valerias(1_234_567))?.track == .slow)
        #expect(settings.overrides.keys.allSatisfy { !$0.hasPrefix(oldKey) })
        #expect(settings.wealth.purchases["potion"]?.boughtAfter == newKey)
        let link = AccessLink(session: valerias(1_234_567), of: try record(valeria, in: store))
        #expect(store.settings(for: pip).wealth.purchases["wand"]?.accessLink == link)
    }

    @Test func thePDFTakesTheFullNumber() async throws {
        let library = library()
        let (store, account) = try await storeBefore116(library: library)
        await readInFull(account, [valerias(1_234_567)], in: store)
        let moved = library.folder.appendingPathComponent("123456-2001/\(newKey).pdf")
        #expect(store.chronicleFiles[valerias(1_234_567).id] == moved)
        #expect(try Data(contentsOf: moved) == pdf)
        #expect(!library.hasFile(at: library.folder.appendingPathComponent("123456-2001/\(oldKey).pdf")))
    }

    /// Another device moved the reading and synced it; this one's roster is older and still lists "777#0".
    @Test func aDeviceWithAnOlderRosterFindsThePDFToo() async throws {
        let library = library()
        let (store, account) = try await storeBefore116(library: library)
        account.replace([SessionFactory.session(), valerias(1_234_567)])
        store.update(valeria) { settings in
            if let transfer = settings.takeSession(oldKey) { settings.file(transfer, under: valerias(1_234_567)) }
        }
        await store.refresh()
        let moved = library.folder.appendingPathComponent("123456-2001/\(newKey).pdf")
        #expect(store.chronicleFiles[valerias(1_234_567).id] == moved)
    }

    @Test func aShortNumberInTheSameEventDoesNotCount() async throws {
        let (store, account) = try await storeBefore116(library: library())
        await readInFull(account, [valerias(1_234_567), valerias(2, title: "#6-06: Another")], in: store)
        #expect(store.settings(for: valeria).wealth.earned[newKey] == 900)
        #expect(store.settings(for: valeria).wealth.earned["777#2"] == nil)
    }

    @Test func twoLongNumbersInOneEventMoveNothing() async throws {
        let (store, account) = try await storeBefore116(library: library())
        await readInFull(account, [valerias(1_234_567), valerias(1_234_568, title: "#6-06: Another")], in: store)
        #expect(store.settings(for: valeria).wealth.earned[oldKey] == 900)
        #expect(store.settings(for: valeria).wealth.earned[newKey] == nil)
    }

    @Test func aSessionStillListedAtZeroKeepsItsData() async throws {
        let (store, account) = try await storeBefore116(library: library())
        await readInFull(account, [valerias(0), valerias(1_234_567, title: "#6-06: Another")], in: store)
        #expect(store.settings(for: valeria).wealth.earned[oldKey] == 900)
        #expect(store.settings(for: valeria).wealth.earned[newKey] == nil)
    }

    @Test func aFullNumberThatHasDataOfItsOwnKeepsIt() async throws {
        let (store, account) = try await storeBefore116(library: library())
        store.update(valeria) { $0.wealth.earned[newKey] = 10 }
        await readInFull(account, [valerias(1_234_567)], in: store)
        #expect(store.settings(for: valeria).wealth.earned[newKey] == 10)
        #expect(store.settings(for: valeria).wealth.earned[oldKey] == 900)
    }

    /// Pip has a session in the same event with no number: "777#0" names it too, but Valeria's data isn't Pip's.
    @Test func anotherCharactersUnnumberedSessionGetsNothing() async throws {
        let pipsSession = UnreportedFactory.pipsSession("#6-07: Pip's", eventCode: "777", sessionNumber: 0)
        let (store, account) = try await storeBefore116(library: library(), others: [pipsSession])
        await readInFull(account, [valerias(1_234_567), pipsSession], in: store)
        #expect(store.settings(for: pip).wealth.earned[oldKey] == nil)
        #expect(store.settings(for: valeria).wealth.earned[newKey] == 900)
    }

    @Test func noMovedSessionGoesByAKeyAtZero() async throws {
        let pipsSession = UnreportedFactory.pipsSession("#6-07: Pip's", eventCode: "777", sessionNumber: 0)
        let (store, account) = try await storeBefore116(library: library(), others: [pipsSession])
        await readInFull(
            account, [valerias(1_234_567), valerias(1_234_568, title: "#6-06: Another"), pipsSession], in: store)
        #expect(store.settings(for: pip).wealth.earned[oldKey] == nil)
        #expect(store.settings(for: valeria).wealth.earned[oldKey] == 900)
    }

    @Test(arguments: [(0, false), (999, false), (1_000, true), (1_234_567, true)])
    func onlyALongNumberHadAKeyAtZero(number: Int, hadOne: Bool) {
        #expect((valerias(number).keyReadAsZero == oldKey) == hadOne)
    }
}
