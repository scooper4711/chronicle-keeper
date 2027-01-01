import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit
#if os(macOS)
import AppKit
#endif

/// A Letter page like paizo.com's: a card's worth of ink in the top left corner, with the card's bottom left blank.
func letterPageWithCard(ink: CGRect, origin: CGPoint = .zero) throws -> Data {
    let data = NSMutableData()
    var page = CGRect(origin: origin, size: CGSize(width: 612, height: 792))
    let consumer = try #require(CGDataConsumer(data: data))
    let context = try #require(CGContext(consumer: consumer, mediaBox: &page, nil))
    context.beginPDFPage(nil)
    context.setFillColor(gray: 0.3, alpha: 1)
    context.fill(ink)
    context.endPDFPage()
    context.closePDF()
    return data as Data
}

struct OrganizedPlayCardTrimmerTests {
    /// Checks that the trimmed page is a 252 × 144 card holding all of the ink, flush with its left and top edges.
    /// It measures the ink against the page's own box, not the Letter page's coordinates: PDFKit on macOS 26
    /// renumbers a cropped page's box to start at 0,0, newer keeps where it was on the Letter page.
    private func expectCard(_ pdf: Data, ink: CGRect) throws {
        let document = try #require(PDFDocument(data: OrganizedPlayCardTrimmer.trim(pdf)))
        let page = try #require(document.page(at: 0))
        // A page only refers to its document, which has to stay while the page is drawn.
        defer { withExtendedLifetime(document) { /* Nothing more to do with it. */ } }
        let box = page.bounds(for: .mediaBox)
        let found = try #require(OrganizedPlayCardTrimmer.inkBounds(of: page))
        #expect(abs(box.width - 252) < 1)
        #expect(abs(box.height - 144) < 1)
        #expect(abs(found.minX - box.minX) < 1)
        #expect(abs(box.maxY - found.maxY) < 1)
        #expect(abs(found.width - ink.width) < 1)
        #expect(abs(found.height - ink.height) < 1)
    }

    @Test func trimsTheLetterPageToACardAsTallAsItsShape() throws {
        let ink = CGRect(x: 63, y: 640, width: 252, height: 135)
        try expectCard(try letterPageWithCard(ink: ink), ink: ink)
    }

    @Test func findsTheCardOnAPageWhoseBoxDoesNotStartAtZero() throws {
        let ink = CGRect(x: 163, y: 840, width: 252, height: 135)
        try expectCard(try letterPageWithCard(ink: ink, origin: CGPoint(x: 100, y: 200)), ink: ink)
    }

    @Test func keepsInkTallerThanACard() {
        let card = OrganizedPlayCardTrimmer.cardBounds(around: CGRect(x: 10, y: 100, width: 100, height: 80))
        #expect(card == CGRect(x: 10, y: 100, width: 100, height: 80))
    }

    @Test func leavesABlankPageAsItWas() throws {
        let blank = try letterPageWithCard(ink: .zero)
        #expect(OrganizedPlayCardTrimmer.trim(blank) == blank)
    }

    @Test func leavesWhatIsNoPDFAsItWas() {
        let page = Data("<html>Sign in</html>".utf8)
        #expect(OrganizedPlayCardTrimmer.trim(page) == page)
    }
}

struct OrganizedPlayCardLinkTests {
    private let base = URL(string: "https://paizo.com")! // swiftlint:disable:this force_unwrapping

    private func link(_ text: String) throws -> OrganizedPlayCardLink? {
        let html = "<p><a href=\"/cgi-bin/WebObjects/Store.woa/wa/downloadOrgPlayCard?file=OrgPlayIDCard.pdf\" "
            + "class=\"button\">\(text)</a></p>"
        return try SummaryPageParser.cardLink(in: html, base: base)
    }

    @Test func readsTheCardsTitleFromTheButton() throws {
        let card = try #require(try link("Download Your\n  Organized Play\n  Card"))
        #expect(card.title == "Organized Play")
        #expect(card.downloadURL.absoluteString
            == "https://paizo.com/cgi-bin/WebObjects/Store.woa/wa/downloadOrgPlayCard?file=OrgPlayIDCard.pdf")
    }

    @Test func aButtonWordedOtherwiseIsStillTheCard() throws {
        #expect(try link("Your ID")?.title == "Organized Play")
    }

    @Test func aPageWithoutTheButtonHasNoCard() throws {
        #expect(try SummaryPageParser.cardLink(in: "<p>Nothing here</p>", base: base) == nil)
    }
}

/// Keeps what was copied, in place of the system pasteboard.
@MainActor
private final class MemoryTextPasteboard: TextPasteboard {
    var copied: [String] = []

    func copy(_ text: String) { copied.append(text) }
}

@MainActor
struct OrganizedPlayCardTextTests {
    private let cardText = "A. Player\nVenture-Lieutenant – Absalom\nplayer@example.com\nID #123456"

    @Test func readsThePlayersNumber() {
        #expect(OrganizedPlayCardText.playerID(in: cardText) == "123456")
        #expect(OrganizedPlayCardText.playerID(in: "ID# 7") == "7")
    }

    @Test func copiesThePlayersNumber() {
        let pasteboard = MemoryTextPasteboard()
        #expect(OrganizedPlayCardText.copyPlayerID(in: cardText, to: pasteboard) == "123456")
        #expect(pasteboard.copied == ["123456"])
    }

    @Test func aCardWithoutANumberCopiesNothing() {
        let pasteboard = MemoryTextPasteboard()
        #expect(OrganizedPlayCardText.copyPlayerID(in: "Organized Play", to: pasteboard) == nil)
        #expect(pasteboard.copied.isEmpty)
    }
}

#if os(macOS)
@MainActor
@Suite(.enabled(if: CGSessionCopyCurrentDictionary() != nil, "The pasteboard needs a desktop session"))
struct SystemTextPasteboardTests {
    @Test func copyReplacesWhatAPasteboardHeld() {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("chronicle-keeper-tests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        pasteboard.copy("old")
        pasteboard.copy("123456")
        #expect(pasteboard.string(forType: .string) == "123456")
        #expect(pasteboard.pasteboardItems?.count == 1)
    }
}
#endif
