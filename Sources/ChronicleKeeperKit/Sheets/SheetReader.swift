import CoreGraphics
import Foundation
import PDFKit
import PictureText
import TablesideShared
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Finds the lines of text in a picture of a page.
public protocol TextRecognizer: Sendable {
    func lines(in image: CGImage) async throws -> [RecognizedLine]
}

/// The system's text recognition, handwriting included, on the device, through the kit's reader: it holds none of the
/// threads all async work shares while it reads, and stops when its task is canceled (#240).
public struct SystemTextRecognizer: TextRecognizer {
    public init() {}

    public func lines(in image: CGImage) async throws -> [RecognizedLine] {
        try await TextReader().lines(in: image).map {
            RecognizedLine(text: LatinLookalikes.latinized($0.text), box: $0.box)
        }
    }
}

/// A picture of a chronicle PDF's first page, the way up it is shown, for text recognition and for showing.
public enum SheetPage {
    /// The width text recognition gets, in pixels. At 1,600 it reads a sheet's printing but missed a lone
    /// handwritten "4" on a real one; from 2,000 up it reads it, in about a fifth of a second.
    public static let recognitionWidth: CGFloat = 2400

    public static func image(of pdf: Data, width: CGFloat = recognitionWidth) -> CGImage? {
        guard let document = PDFDocument(data: pdf), let page = document.page(at: 0) else { return nil }
        // A page only refers to its document, which has to stay while the page is drawn.
        return withExtendedLifetime(document) { image(of: page, width: width).map { inSRGB($0) ?? $0 } }
    }

    /// PDFKit draws a page in the color profile of the screen, and what is recognized must not depend on that: with
    /// one screen's, a clearly printed line was missed.
    private static func inSRGB(_ picture: CGImage) -> CGImage? {
        guard let sRGB = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: picture.width, height: picture.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        return context.makeImage()
    }

    public static func image(of page: PDFPage, width pixelWidth: CGFloat = recognitionWidth) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let isSideways = page.rotation % 180 != 0
        let size = isSideways ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
        guard size.width > 0 else { return nil }
        let picture = page.thumbnail(
            of: CGSize(width: pixelWidth, height: pixelWidth * size.height / size.width), for: .mediaBox)
        #if os(macOS)
        return picture.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        return picture.cgImage
        #endif
    }
}

extension SheetPage {
    /// The PDF with every page turned clockwise by a number of quarter turns (negative for counterclockwise), as
    /// the user turns a sheet that came in sideways; nil when it isn't a PDF.
    public static func turned(_ pdf: Data, quarterTurns: Int) -> Data? {
        guard let document = PDFDocument(data: pdf), document.pageCount > 0 else { return nil }
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            page.rotation = (((page.rotation + quarterTurns * 90) % 360) + 360) % 360
        }
        return document.dataRepresentation()
    }

    /// A box given in fractions of the page as it is shown (`y` from the top), in the page's own points: the
    /// reverse of `PDFTextLines.unitBox`, for marking on the page where a value was read.
    public static func pageBox(of unitBox: CGRect, on page: PDFPage) -> CGRect {
        let media = page.bounds(for: .mediaBox)
        let upright = PDFTextLines.turned(unitBox, by: 360 - page.rotation)
        return CGRect(
            x: media.minX + upright.minX * media.width, y: media.maxY - upright.maxY * media.height,
            width: upright.width * media.width, height: upright.height * media.height)
    }
}

/// Reads a chronicle sheet's PDF (R1.10): from its own text where that gives a reward, otherwise by text
/// recognition on a picture of the page.
public struct SheetReader: Sendable {
    private let recognizer: any TextRecognizer

    public init(recognizer: any TextRecognizer = SystemTextRecognizer()) {
        self.recognizer = recognizer
    }

    public func reading(of pdf: Data) async throws -> SheetReading {
        try await locatedReading(of: pdf).reading
    }

    /// The reading with where on the page each value was found (R1.11). Throws only when its task is canceled: a sheet
    /// that wasn't read to the end isn't one with nothing on it.
    public func locatedReading(of pdf: Data) async throws -> LocatedReading {
        let written = SheetInterpreter.locatedReading(of: PDFTextLines.lines(of: pdf), source: .pdfText)
        guard !Self.isComplete(written.reading), let image = SheetPage.image(of: pdf) else { return written }
        let lines = try? await recognizer.lines(in: image)
        try Task.checkCancellation()
        let recognized = SheetInterpreter.locatedReading(of: lines ?? [], source: .recognized)
        // A blank sheet's own text still names the adventure, where recognition may find nothing at all.
        return recognized.reading.isEmpty ? written : recognized
    }

    /// Whether the PDF's own text gave a reward, as a sheet a program filled in does: a scan gives nothing, and a
    /// sheet whose values were written on by hand or flattened into a picture gives only its printing. The code
    /// doesn't count, as some sheets print none.
    private static func isComplete(_ reading: SheetReading) -> Bool {
        reading.xp != nil || reading.funds != nil
    }
}
