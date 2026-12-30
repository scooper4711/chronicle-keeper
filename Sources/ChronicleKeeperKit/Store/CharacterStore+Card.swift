import Foundation

/// The player's Organized Play ID card: downloaded on each refresh, trimmed to the card and kept with the account.
extension CharacterStore {
    /// Starts downloading the card on each refresh, from paizo.com or a stand-in.
    public func useCardSource(_ source: OrganizedPlayCardSource) {
        cardSource = source
    }

    func loadCard() {
        cardPDF = attempt { try repository.loadCard() } ?? nil
    }

    /// Downloads the card the refresh found, trims it and keeps it. The card kept before stays when the Summary tab
    /// has no button or the site hands over no PDF, and a card that arrives after the user signed out is dropped.
    func downloadCard() async {
        guard let source = cardSource, let link = snapshot?.card else { return }
        let signOutsBefore = signOuts
        do {
            guard let pdf = try await source.cardPDF(from: link), signOuts == signOutsBefore else { return }
            // Drawing and scanning the page takes a moment: off the main actor, so the window doesn't stall.
            let card = await Task.detached { OrganizedPlayCardTrimmer.trim(pdf) }.value
            guard signOuts == signOutsBefore else { return }
            try repository.saveCard(card)
            cardPDF = card
        } catch {
            if !(error is CancellationError) { errorMessage = FailureMessage.text(for: error) }
        }
    }
}
