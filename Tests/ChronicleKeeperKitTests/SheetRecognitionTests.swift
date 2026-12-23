import CoreGraphics
import Foundation
import PDFKit
import PictureTextTestSupport
import Testing
@testable import ChronicleKeeperKit

/// What a line that recognition finds besides the sheet's own does to a reading (#240): text recognition can give one
/// more line than another version of it did, and a value must never change for that.
struct ExtraLineTests {
    private func reading(with extra: RecognizedLine?) async throws -> SheetReading {
        let sheet = SheetPDFFactory.filledSheet().map { SheetLineFactory.line($0.text, left: $0.left, top: $0.top) }
        let printed = try SheetPDFFactory.pdf(SheetPDFFactory.filledSheet(xp: "", gold: ""))
        let recognizer = RecordedRecognizer(sheet + [extra].compactMap(\.self))
        return try await SheetReader(recognizer: recognizer).reading(of: printed)
    }

    @Test func aLineBesideALabelChangesNothing() async throws {
        let plain = try await reading(with: nil)
        #expect(plain.xp == 4 && plain.funds == 1_120)
        for top in [0.341, 0.443] {
            let beside = SheetLineFactory.line("7", left: 0.70, top: top, width: 0.01)
            #expect(try await reading(with: beside) == plain)
        }
    }

    @Test func aSecondLineInABoxLeavesItsValueUnread() async throws {
        let reading = try await reading(with: SheetLineFactory.line("7", left: 0.88, top: 0.355, width: 0.01))
        #expect(reading.xp == nil)
        #expect(reading.funds == 1_120)
    }
}

/// Answers only once its task is canceled, as a recognizer that is still busy with a page.
private struct BusyRecognizer: TextRecognizer {
    func lines(in _: CGImage) async throws -> [RecognizedLine] {
        try await Task.sleep(for: .seconds(60))
        return []
    }
}

struct CanceledReadingTests {
    @Test func aCanceledReadingIsNotASheetWithNothingOnIt() async throws {
        let printed = try SheetPDFFactory.pdf(SheetPDFFactory.filledSheet(xp: "", gold: ""))
        let task = Task { try await SheetReader(recognizer: BusyRecognizer()).reading(of: printed) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}

/// The system's recognition itself, on pictures of drawn pages.
@Suite(.enabled("Text recognition doesn't work on this machine") { await canReadPictures() })
struct SystemTextRecognizerTests {
    @Test func printedTextIsRecognizedWhereItIs() async throws {
        let pdf = try SheetPDFFactory.pdf([PlacedText("XP Gained", 0.3, 0.3), PlacedText("Total XP", 0.3, 0.6)])
        let image = try #require(SheetPage.image(of: pdf))
        let lines = try await SystemTextRecognizer().lines(in: image)
        let upper = try #require(lines.first { $0.text.contains("XP Gained") })
        let lower = try #require(lines.first { $0.text.contains("Total XP") })
        #expect(upper.box.minY < lower.box.minY)
        #expect(abs(upper.box.minY - 0.3) < 0.03)
    }

    /// A drawn sheet as a scan gives it, a picture without text of its own, with a line beside a label.
    @Test func aPictureOfASheetIsRead() async throws {
        let sheet = SheetPDFFactory.filledSheet() + [PlacedText("Downtime", 0.68, 0.341)]
        let image = try #require(SheetPage.image(of: try SheetPDFFactory.pdf(sheet)))
        let scan = try Self.scan(of: image)
        #expect(PDFTextLines.lines(of: scan).isEmpty)
        let reading = try await SheetReader().reading(of: scan)
        #expect(reading.source == .recognized)
        #expect(reading.code == "3-03")
        #expect(reading.xp == 4)
        #expect(reading.funds == 1_120)
    }

    private static func scan(of image: CGImage) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: SheetPDFFactory.page)
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.draw(image, in: box)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }
}
