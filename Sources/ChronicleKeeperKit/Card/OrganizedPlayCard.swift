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

/// What the card says, read from its PDF's own text.
public enum OrganizedPlayCardText {
    /// The player's Organized Play number of the card's "ID #2409343" line, or nil when the text has none.
    public static func playerID(in text: String) -> String? {
        text.firstMatch(of: /ID\s*#\s*(\d+)/).map { String($0.1) }
    }

    /// Copies the player's number to the pasteboard and says what was copied, or nil when the text has none.
    @MainActor
    public static func copyPlayerID(in text: String, to pasteboard: any TextPasteboard) -> String? {
        guard let id = playerID(in: text) else { return nil }
        pasteboard.copy(id)
        return id
    }
}
