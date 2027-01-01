import Foundation
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A session reported for the wrong character, which paizo.com then moves to the right one (#55): what the user
/// kept for it follows it.
@MainActor
struct MovedSessionTests: UnreportedStoreTesting {
    private var sessionKey: String { "777#2" }

    /// The session as paizo.com first lists it, for Valeria, and after the correction, for Pip.
    private var valeriasSession: PlayedSession { reported }
    private var pipsSession: PlayedSession {
        UnreportedFactory.pipsSession("#6-05: Ashes Over Highhelm", eventCode: "777")
    }

    /// Valeria's session with a sheet, gold and a correction, and a purchase of Pip's linked to the sheet.
    private func storeWithValeriasSession(
        library: ChronicleLibrary, hasSheet: Bool = true,
        repository: any CharacterRepository = InMemoryCharacterRepository()
    ) async throws -> (CharacterStore, AccountBox) {
        let account = AccountBox(sessions: [SessionFactory.session(), valeriasSession])
        let store = await store(account, library: library, repository: repository)
        if hasSheet {
            store.attachChronicle(pdf, to: valeriasSession, characterNumber: valeria)
            store.keep(UnreportedFactory.reading(code: "6-05"), for: valeriasSession, characterNumber: valeria)
        }
        let valeriaRecord = try record(valeria, in: store)
        store.update(valeria) { settings in
            settings.wealth.earned[sessionKey] = 900
            settings.wealth.pregenLevels[sessionKey] = 3
            settings.setOverride(SessionOverride(track: .slow), for: valeriasSession)
        }
        store.update(pip) { settings in
            var wand = Purchase(id: "wand", name: "Wand", unitPrice: 300)
            wand.accessLink = AccessLink(session: valeriasSession, of: valeriaRecord)
            settings.wealth.add(wand)
        }
        return (store, account)
    }

    private func moveToPip(_ account: AccountBox, in store: CharacterStore) async {
        account.replace([SessionFactory.session(), pipsSession])
        await store.refresh()
    }

    /// The move is one save: none leaves the gold under both characters or under neither, and the purchase linked
    /// to the sheet points at it where it is (#215).
    @Test func noSaveHoldsHalfTheMove() async throws {
        let repository = SaveRecordingRepository()
        let (store, account) = try await storeWithValeriasSession(library: library(), repository: repository)
        let valeriaRecord = try record(valeria, in: store)
        repository.forget()
        await moveToPip(account, in: store)
        let saves = repository.savedSettings
        #expect(!saves.isEmpty)
        for saved in saves {
            let atValeria = saved[valeria]?.wealth.earned[sessionKey] != nil
            let atPip = saved[pip]?.wealth.earned[sessionKey] != nil
            #expect(atValeria != atPip, "the gold is under both or neither")
            #expect((saved[pip]?.wealth.pregenLevels[sessionKey] != nil) == atPip, "the pregen mark is left behind")
            let wand = saved[pip]?.wealth.purchases["wand"]?.accessLink
            let oldLink = AccessLink(session: valeriasSession, of: valeriaRecord)
            #expect((wand == oldLink) == atValeria, "the link points at a sheet that isn't there")
        }
        #expect(saves.last?[pip]?.wealth.earned[sessionKey] == 900)
    }

    /// An update that changes nothing isn't saved, not even for a character without settings yet.
    @Test func anUpdateThatChangesNothingIsntSaved() async throws {
        let repository = SaveRecordingRepository()
        let store = await store(AccountBox(), repository: repository)
        repository.forget()
        store.update("123456-9999") { _ in /* Nothing changes. */ }
        store.update(valeria) { $0.wealth.earned["777#9"] = 100 }
        #expect(repository.savedSettings.count == 1)
        #expect(repository.savedSettings.last?["123456-9999"] == nil)
    }

    @Test func theSheetGoldAndCorrectionFollowTheSession() async throws {
        let library = library()
        let (store, account) = try await storeWithValeriasSession(library: library)
        await moveToPip(account, in: store)
        let valeriaSettings = store.settings(for: valeria)
        #expect(valeriaSettings.wealth.sheetReadings[sessionKey] == nil)
        #expect(valeriaSettings.wealth.earned[sessionKey] == nil)
        #expect(valeriaSettings.overrides.keys.allSatisfy { !$0.hasPrefix(sessionKey) })
        let pipRecord = try record(pip, in: store)
        #expect(pipRecord.settings.wealth.sheetReadings[sessionKey]?.code == "6-05")
        #expect(pipRecord.settings.wealth.earned[sessionKey] == 900)
        #expect(pipRecord.settings.override(for: pipsSession)?.track == .slow)
        let link = AccessLink(session: pipsSession, of: pipRecord)
        #expect(pipRecord.settings.wealth.purchases["wand"]?.accessLink == link)
    }

    @Test func thePDFMovesToTheNewCharactersFolder() async throws {
        let library = library()
        let (store, account) = try await storeWithValeriasSession(library: library)
        await moveToPip(account, in: store)
        let moved = library.folder.appendingPathComponent("123456-2002/777#2.pdf")
        #expect(store.chronicleFiles[pipsSession.id] == moved)
        #expect(try Data(contentsOf: moved) == pdf)
        #expect(!library.hasFile(at: library.folder.appendingPathComponent("123456-2001/777#2.pdf")))
    }

    @Test func goldWithoutASheetFollowsToo() async throws {
        let (store, account) = try await storeWithValeriasSession(library: library(), hasSheet: false)
        await moveToPip(account, in: store)
        #expect(store.settings(for: valeria).wealth.earned[sessionKey] == nil)
        #expect(store.settings(for: pip).wealth.earned[sessionKey] == 900)
    }

    @Test func aSessionThatHasASheetThereKeepsIt() async throws {
        let (store, account) = try await storeWithValeriasSession(library: library())
        let pipsOwn = UnreportedFactory.reading(code: "6-05") { $0.xp = 2 }
        store.update(pip) { $0.wealth.sheetReadings[sessionKey] = pipsOwn }
        await moveToPip(account, in: store)
        #expect(store.settings(for: pip).wealth.sheetReadings[sessionKey]?.xp == 2)
        #expect(store.settings(for: valeria).wealth.sheetReadings[sessionKey]?.xp == 4)
    }

    /// Another device moved the data to Pip and synced it, but this one hasn't read paizo.com since: its roster
    /// still lists the session for Valeria. Nothing moves back, neither the data nor the PDF.
    @Test func aDeviceWithAnOlderRosterMovesNothingBack() async throws {
        let library = library()
        let (store, _) = try await storeWithValeriasSession(library: library)
        let moved = library.folder.appendingPathComponent("123456-2002/777#2.pdf")
        try FileManager.default.createDirectory(
            at: moved.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(
            at: library.folder.appendingPathComponent("123456-2001/777#2.pdf"), to: moved)
        store.update(valeria) { _ = $0.takeSession(sessionKey) }
        store.update(pip) { $0.wealth.sheetReadings[sessionKey] = UnreportedFactory.reading(code: "6-05") }
        store.locateChronicleFiles()
        #expect(store.settings(for: valeria).wealth.sheetReadings[sessionKey] == nil)
        #expect(store.settings(for: pip).wealth.sheetReadings[sessionKey] != nil)
        #expect(library.hasFile(at: moved))
        #expect(store.chronicleFiles[valeriasSession.id] == nil)
    }

    @Test func aSessionNobodyListsAnyMoreStaysWhereItWas() async throws {
        let (store, account) = try await storeWithValeriasSession(library: library())
        account.replace([SessionFactory.session()])
        await store.refresh()
        #expect(store.settings(for: valeria).wealth.sheetReadings[sessionKey] != nil)
        #expect(store.settings(for: pip).wealth.sheetReadings[sessionKey] == nil)
    }
}
