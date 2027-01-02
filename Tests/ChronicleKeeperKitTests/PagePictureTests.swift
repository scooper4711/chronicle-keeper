import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A PDF from outside can give its page any size at all, and no picture of it may end the app.
struct PagePictureTests {
    /// A one-page PDF with a media box written exactly as given.
    private static func pdf(mediaBox: String) -> Data {
        let content = "0 0 5 5 re f"
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R >>", "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [\(mediaBox)] /Contents 4 0 R /Resources << >> >>",
            "<< /Length \(content.utf8.count) >>\nstream\n\(content)\nendstream"
        ]
        var text = "%PDF-1.4\n"
        var offsets: [String] = []
        for (index, object) in objects.enumerated() {
            offsets.append(String(format: "%010d 00000 n \n", text.utf8.count))
            text += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let start = text.utf8.count
        text += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n" + offsets.joined()
        text += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n"
        return Data(text.utf8)
    }

    @Test(arguments: [
        "0 0 0 0", "0 0 0 792", "0 0 0.0000000000001 792", "0 0 612 99999999999999999999",
        "0 0 99999999999999999999 99999999999999999999"
    ])
    func aPageWithNoProperSizeHasNoPicture(mediaBox: String) throws {
        let pdf = Self.pdf(mediaBox: mediaBox)
        #expect(SheetPage.image(of: pdf) == nil)
        #expect(OrganizedPlayCardTrimmer.trim(pdf) == pdf)
        #expect(!SheetPage.hasPageSize(pdf))
        #expect(PDFTextLines.lines(of: pdf).isEmpty)
    }

    /// The smallest and the largest sides a page may have, lying down and standing up.
    @Test(arguments: ["1 14400", "14400 1", "1 1", "1000000 1000000", "612 1000000", "1000000 1"])
    func anOddlyShapedPageHasASmallerPicture(size: String) throws {
        let pdf = Self.pdf(mediaBox: "0 0 \(size)")
        let image = try #require(SheetPage.image(of: pdf))
        #expect(image.width >= 1 && image.height >= 1)
        #expect(max(image.width, image.height) <= 10_000 && image.width * image.height <= 25_010_000)
        #expect(SheetPage.hasPageSize(pdf))
        _ = OrganizedPlayCardTrimmer.trim(pdf)
    }

    @Test func anOrdinaryPageHasTheWidthAskedFor() throws {
        for width in [1, 800, 1600, 2400] as [CGFloat] {
            let picture = try #require(PagePicture(of: CGSize(width: 612, height: 792), width: width))
            #expect(picture.width == Int(width) && picture.height == max(1, Int((width * 792 / 612).rounded())))
        }
        let long = try #require(PagePicture(of: CGSize(width: 612, height: 792 * 3), width: 2400))
        #expect(long.width == 2400)
    }

    @Test(arguments: [
        CGSize(width: -612, height: 792), CGSize(width: 612, height: CGFloat.infinity),
        CGSize(width: CGFloat.nan, height: 792), CGSize(width: 612, height: CGFloat.nan), .zero
    ])
    func whatIsNoSizeGivesNone(size: CGSize) {
        #expect(PagePicture(of: size, width: 800) == nil)
        #expect(PagePicture(of: size, scale: 2) == nil)
    }

    /// The card is found at the same place in a picture that is smaller than asked for.
    @Test func inkOnAVeryLargePageIsFoundWhereItIs() throws {
        let page = try #require(PDFDocument(data: Self.pdf(mediaBox: "0 0 10000 10000"))?.page(at: 0))
        let ink = try #require(OrganizedPlayCardTrimmer.inkBounds(of: page))
        #expect(abs(ink.minX) < 2.5 && abs(ink.minY) < 2.5 && abs(ink.maxX - 5) < 2.5 && abs(ink.maxY - 5) < 2.5)
    }
}
