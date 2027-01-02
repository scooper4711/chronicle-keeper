import CoreGraphics
import Foundation
import PDFKit

/// A chronicle PDF's first pages as pictures, or why there are none, which the app tells the player.
public enum SheetDrawing: Sendable {
    case pages([CGImage], pageCount: Int)
    /// A PDF whose page has no size that could be drawn.
    case noPageSize
    /// Not a PDF that can be drawn.
    case unreadable

    /// A chronicle sheet is one page; a longer PDF shows its start.
    static let pageLimit = 3
    /// Sharp at full width on an iPad and in a Mac window.
    private static let pixelWidth: CGFloat = 1600

    public init(of file: URL) {
        guard let document = PDFDocument(url: file), let first = document.page(at: 0) else {
            self = .unreadable
            return
        }
        let pages = (0..<min(document.pageCount, Self.pageLimit)).compactMap { index in
            document.page(at: index).flatMap { SheetPage.image(of: $0, width: Self.pixelWidth) }
        }
        if !pages.isEmpty {
            self = .pages(pages, pageCount: document.pageCount)
        } else {
            self = SheetPage.hasPageSize(first) ? .unreadable : .noPageSize
        }
    }
}
