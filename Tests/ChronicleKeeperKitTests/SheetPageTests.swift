import AppKit
import Foundation
import PDFKit
import Testing
@testable import ChronicleKeeperKit

/// What a page's picture shows, whatever screen the device has (#279).
struct SheetPageTests {
    /// The thumbnail PDFKit gives beside a wide-gamut screen, on a Mac without one too. A picture made from it has
    /// other colors than the page.
    private final class WideGamutPage: PDFPage {
        override func thumbnail(of size: CGSize, for box: PDFDisplayBox) -> NSImage {
            guard let space = CGColorSpace(name: CGColorSpace.displayP3), let context = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return NSImage() }
            context.scaleBy(x: size.width / bounds(for: box).width, y: size.height / bounds(for: box).height)
            draw(with: box, to: context)
            return context.makeImage().map { NSImage(cgImage: $0, size: size) } ?? NSImage()
        }
    }

    private final class WideGamutDocument: NSObject, PDFDocumentDelegate {
        func classForPage() -> AnyClass { WideGamutPage.self }
    }

    private struct Patch {
        let color: [UInt8]
        let box: CGRect
    }

    @Test func thePictureHasThePagesOwnColors() throws {
        let patches = (0..<20).map { index in
            let color = [UInt8(index * 12), UInt8(240 - index * 9), UInt8((index * 71) % 256)]
            return Patch(color: color, box: CGRect(x: index * 10, y: 0, width: 10, height: 20))
        }
        let pdf = try Self.pdf(patches, box: CGRect(x: 0, y: 0, width: 200, height: 20))
        let document = try #require(PDFDocument(data: pdf))
        let screen = WideGamutDocument()
        document.delegate = screen
        let page = try #require(document.page(at: 0) as? WideGamutPage)
        let image = try #require(SheetPage.image(of: page, width: 200))
        for patch in patches {
            #expect(try Self.color(in: image, column: Int(patch.box.midX), row: 10) == patch.color)
        }
        withExtendedLifetime(screen) {}
    }

    /// A mark in the page's upper left corner goes around with it, also when the page's corner isn't at zero.
    @Test(arguments: [(0, 10, 10), (1, 190, 10), (2, 90, 190), (3, 10, 90)])
    func aTurnedPageIsShownTheWayItIsTurned(quarterTurns: Int, column: Int, row: Int) throws {
        let box = CGRect(x: 30, y: 50, width: 100, height: 200)
        let mark = Patch(color: [0, 0, 0], box: CGRect(x: 30, y: 230, width: 20, height: 20))
        let turned = try #require(SheetPage.turned(try Self.pdf([mark], box: box), quarterTurns: quarterTurns))
        let isSideways = quarterTurns % 2 == 1
        let image = try #require(SheetPage.image(of: turned, width: isSideways ? 200 : 100))
        #expect(image.width == (isSideways ? 200 : 100) && image.height == (isSideways ? 100 : 200))
        #expect(try Self.color(in: image, column: column, row: row) == [0, 0, 0])
        #expect(try Self.color(in: image, column: image.width / 2, row: image.height / 2) == [255, 255, 255])
    }

    private static func pdf(_ patches: [Patch], box: CGRect) throws -> Data {
        let data = NSMutableData()
        var box = box
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        let sRGB = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        context.beginPDFPage(nil)
        for patch in patches {
            let parts = patch.color.map { CGFloat($0) / 255 } + [1]
            context.setFillColor(try #require(CGColor(colorSpace: sRGB, components: parts)))
            context.fill(patch.box)
        }
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    /// The red, green and blue of a pixel, counted from the upper left corner.
    private static func color(in image: CGImage, column: Int, row: Int) throws -> [UInt8] {
        #expect(image.colorSpace?.name == CGColorSpace.sRGB)
        let data = try #require(image.dataProvider?.data as Data?)
        let start = row * image.bytesPerRow + column * image.bitsPerPixel / 8
        return Array(data[start..<start + 3])
    }
}
