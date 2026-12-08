import Foundation

/// The Summary tab's "Download Your … Card" button, which hands over the player's Organized Play ID card as a PDF.
public struct OrganizedPlayCardLink: Codable, Equatable, Sendable {
    /// What the button calls the card: "Venture-Captain", "Organized Play" and so on.
    public let title: String
    public let downloadURL: URL

    public init(title: String, downloadURL: URL) {
        self.title = title
        self.downloadURL = downloadURL
    }
}

/// Where the Organized Play ID card comes from: paizo.com, or a stand-in in tests.
public protocol OrganizedPlayCardSource: Sendable {
    /// The card's PDF as paizo.com hands it over, or nil when the site answers with a page instead.
    func cardPDF(from link: OrganizedPlayCardLink) async throws -> Data?
}
