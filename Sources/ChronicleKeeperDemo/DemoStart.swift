import ChronicleKeeperAccount
import ChronicleKeeperKit
import Foundation

extension AccountSession {
    /// `sessions` are added to the demo account's own, for a UI test that needs them.
    public func startDemo(adding sessions: [PlayedSession] = []) {
        let demo = CharacterStore(repository: InMemoryCharacterRepository(settings: DemoWealth.settings)) {
            DemoAccount.snapshot(fetchedAt: Date(), adding: sessions)
        }
        demo.useRewardSource(DemoRewards.Source())
        showDemo(demo)
        let downloads = BoonDownloads(
            library: BoonLibrary(folder: Self.emptyFolder("Demo Boons")), source: DemoBoons.Source())
        let chronicles = ChronicleLibrary(folder: Self.emptyFolder("Demo Chronicles"))
        Task {
            await demo.refresh()
            await demo.useBoonDownloads(downloads)
            do { try DemoChronicles.addSheet(to: chronicles) } catch { demo.reportFailure(error) }
            demo.useChronicleLibrary(chronicles)
        }
    }

    /// A temporary folder without what an earlier demo left in it.
    private static func emptyFolder(_ name: String) -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        return folder
    }
}
