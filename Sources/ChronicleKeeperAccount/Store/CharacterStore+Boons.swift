import ChronicleKeeperKit
import Foundation

/// How far the boon downloads have come, for the status bar.
public struct BoonDownloadCount: Equatable, Sendable {
    public internal(set) var done: Int
    public let total: Int
}

/// Boon PDFs: finding the ones in the library and downloading the rest.
extension CharacterStore {
    /// Starts keeping boon PDFs, finds the ones already in the library, and downloads the rest.
    public func useBoonDownloads(_ downloads: BoonDownloads) async {
        boonDownloads = downloads
        locateBoonFiles()
        if lastRefresh != nil { await downloadMissingBoons() }
    }

    /// Downloads each boon whose PDF isn't in the library yet, and waits for them: one another device already
    /// saved to iCloud Drive counts as there.
    public func downloadMissingBoons() async {
        startBoonDownloads()
        await waitForBoons()
    }

    /// Starts downloading the missing boons, one after another, without holding up whoever asked: a new user may have
    /// hundreds (R1.7). One run at a time: asked during one, it has the run look again when it ends, since a refresh
    /// may have brought boons the run didn't know of.
    func startBoonDownloads() {
        guard let downloads = boonDownloads else { return }
        guard boonFetch == nil else {
            boonsToRecheck = true
            return
        }
        let missing = missingBoons(snapshot?.boons ?? [], in: downloads.library)
        guard !missing.isEmpty else { return }
        let signOutsBefore = signOuts
        boonDownload = BoonDownloadCount(done: 0, total: missing.count)
        boonFetch = Task {
            let finished = await download(missing, with: downloads, signOutsBefore: signOutsBefore)
            guard signOuts == signOutsBefore else { return }
            boonFetch = nil
            boonDownload = nil
            // Only after a run that got through: one that failed leaves the rest to the next refresh.
            if boonsToRecheck, finished {
                boonsToRecheck = false
                startBoonDownloads()
            }
        }
    }

    /// Waits for the boon downloads under way, if there are any.
    public func waitForBoons() async {
        await boonFetch?.value
    }

    /// Stops the boon downloads, as when signing out.
    func stopBoonDownloads() {
        boonFetch?.cancel()
        boonFetch = nil
        boonDownload = nil
        boonsToRecheck = false
    }

    /// Downloads the boons in turn, and says whether it got through them all. The first failure stops them and says
    /// why; signing out or in anew stops them quietly and keeps nothing more.
    private func download(
        _ missing: [(Boon, URL)], with downloads: BoonDownloads, signOutsBefore: Int
    ) async -> Bool {
        for (boon, url) in missing {
            guard !Task.isCancelled, signOuts == signOutsBefore else { return false }
            do {
                guard let data = try await downloads.source.pdf(for: boon) else {
                    if signOuts == signOutsBefore { unavailableBoons.insert(boon.id) }
                    boonDownload?.done += 1
                    continue
                }
                guard signOuts == signOutsBefore else { return false }
                try downloads.library.save(data, to: url)
                boonFiles[boon.id] = url
                unavailableBoons.remove(boon.id)
                boonDownload?.done += 1
            } catch {
                let isCanceled = Task.isCancelled || error is CancellationError
                if signOuts == signOutsBefore, !isCanceled { errorMessage = FailureMessage.text(for: error) }
                return false
            }
        }
        return true
    }

    private func missingBoons(_ boons: [Boon], in library: BoonLibrary) -> [(Boon, URL)] {
        locateBoonFiles()
        let urls = library.fileURLs(for: boons)
        return boons.compactMap { boon in
            guard boonFiles[boon.id] == nil, let url = urls[boon.id] else { return nil }
            return (boon, url)
        }
    }

    func locateBoonFiles() {
        guard let library = boonDownloads?.library else { return }
        boonFiles = library.fileURLs(for: snapshot?.boons ?? []).filter { library.hasFile(at: $0.value) }
    }
}
