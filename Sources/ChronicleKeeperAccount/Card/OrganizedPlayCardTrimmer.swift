import ChronicleKeeperKit
import CoreGraphics
import Foundation
import PDFKit

/// Trims paizo.com's ID card PDF, a Letter page with the card in its top left corner, down to the card.
///
/// The card is found where the page has ink, not at a fixed place, so a card with another title or a page laid out
/// anew still comes out whole. The card's own white bottom has no ink, so the found area is made as tall as a
/// 3.5 × 2 inch card from its top edge.
public enum OrganizedPlayCardTrimmer {
    /// A wallet card's width over its height: 3.5 by 2 inches.
    static let cardAspectRatio: CGFloat = 3.5 / 2
    /// Pixels per point of the picture that ink is looked for in.
    static let scale: CGFloat = 2
    /// A pixel darker than this, of 255, is ink.
    static let inkThreshold: UInt8 = 245

    /// The PDF cropped to the card, or the PDF as it was when it has no page or no ink to find.
    public static func trim(_ pdf: Data) -> Data {
        guard let document = PDFDocument(data: pdf), let page = document.page(at: 0),
              let ink = inkBounds(of: page), let card = cardBounds(around: ink) else { return pdf }
        page.setBounds(card, for: .mediaBox)
        page.setBounds(card, for: .cropBox)
        return document.dataRepresentation() ?? pdf
    }

    /// The card that holds the ink: as wide as the ink, and at least as tall as a card that wide, from the top.
    static func cardBounds(around ink: CGRect) -> CGRect? {
        guard ink.width > 0, ink.height > 0 else { return nil }
        let height = max(ink.height, ink.width / cardAspectRatio)
        return CGRect(x: ink.minX, y: ink.maxY - height, width: ink.width, height: height)
    }

    /// Where the page has ink, in the page's own coordinates; nil for a blank page.
    static func inkBounds(of page: PDFPage) -> CGRect? {
        let box = page.bounds(for: .mediaBox)
        guard let pixels = GrayPicture(of: page, box: box, scale: scale) else { return nil }
        return pixels.inkBounds(darkerThan: inkThreshold).map { found in
            CGRect(x: box.minX + found.minX / pixels.scale, y: box.minY + found.minY / pixels.scale,
                   width: found.width / pixels.scale, height: found.height / pixels.scale)
        }
    }
}

/// A page drawn in gray on white, one byte a pixel, with its rows from the bottom up as the page's coordinates go.
private struct GrayPicture {
    let width: Int
    let height: Int
    /// Pixels per point, less than asked for where the page is very large.
    let scale: CGFloat
    let bytes: [UInt8]

    init?(of page: PDFPage, box: CGRect, scale: CGFloat) {
        guard let picture = PagePicture(of: box.size, scale: scale) else { return nil }
        (width, height) = (picture.width, picture.height)
        self.scale = picture.scale
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: picture.scale, y: picture.scale)
        // PDFKit draws the box with its origin at the context's, so the box needs no moving here.
        page.draw(with: .mediaBox, to: context)
        guard let data = context.data else { return nil }
        // A bitmap context's memory starts at its top row.
        let (columns, count) = (width, width * height)
        let rows = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: count)
        bytes = (0..<height).reversed().flatMap { row in rows[(row * columns)..<((row + 1) * columns)] }
    }

    /// The smallest rectangle, in pixels, that holds every pixel darker than the threshold.
    func inkBounds(darkerThan threshold: UInt8) -> CGRect? {
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        for row in 0..<height {
            for column in 0..<width where bytes[row * width + column] < threshold {
                minX = min(minX, column)
                maxX = max(maxX, column)
                minY = min(minY, row)
                maxY = max(maxY, row)
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
