import UIKit
import XCTest

extension UIImage {
    /// How much of the area, in points and as far as it is on the image, differs clearly in brightness from the
    /// area's most common shade, its ground: the share its text takes up, and 0 for a blank page.
    func shareOfInk(in area: CGRect) throws -> Double {
        let visible = area.intersection(CGRect(origin: .zero, size: size))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: visible.size, format: format).image { _ in
            draw(at: CGPoint(x: -visible.minX, y: -visible.minY))
        }
        let shades = try XCTUnwrap(picture.cgImage).shades()
        let counts = Dictionary(grouping: shades, by: { $0 }).mapValues(\.count)
        let ground = try XCTUnwrap(counts.max { $0.value < $1.value }?.key)
        return Double(shades.count { abs(Int($0) - Int(ground)) > 60 }) / Double(shades.count)
    }
}

private extension CGImage {
    /// Each pixel's brightness, from 0 to 255.
    func shades() throws -> [UInt8] {
        var shades = [UInt8](repeating: 0, count: width * height)
        let context = try XCTUnwrap(CGContext(
            data: &shades, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
        return shades
    }
}
