import Foundation
import RecordFiles
import Testing

@Suite struct CSVTextTests {
    private func cells(_ text: String) throws -> [[String]] {
        try CSVText.rows(in: Data(text.utf8)).map(\.cells)
    }

    @Test func everyCellComesBackAsItWas() throws {
        let rows = [
            ["Name", "Notes", ""],
            ["Pip, the \"Brave\"", "two\nlines\r\nand three", " spaces "],
            ["Łucja ルーシー 🎲", "semi;colon\tand tab", "'"]
        ]
        #expect(try CSVText.rows(in: CSVText.data(of: rows)).map(\.cells) == rows)
    }

    @Test func excelSeesThatItIsUTF8() {
        #expect(CSVText.data(of: [["A"]]).starts(with: [0xEF, 0xBB, 0xBF]))
    }

    @Test(arguments: ["a,b\r\nc,d\r\n", "a,b\nc,d", "a,b\rc,d\r", "a;b\nc;d\n", "a\tb\nc\td"])
    func everySeparatorAndLineEndIsRead(text: String) throws {
        #expect(try cells(text) == [["a", "b"], ["c", "d"]])
    }

    @Test func aSemicolonFileKeepsItsDecimalCommas() throws {
        #expect(try cells("Item;Price\nRope;0,5\n") == [["Item", "Price"], ["Rope", "0,5"]])
    }

    @Test func aSeparatorInAQuotedHeadingDoesNotCount() throws {
        #expect(try cells("\"a;b;c\",d\n1,2") == [["a;b;c", "d"], ["1", "2"]])
    }

    @Test func rowsAreNumberedAsASpreadsheetShowsThem() throws {
        let rows = try CSVText.rows(in: Data("a\n\"one\ntwo\"\n\nb\n".utf8))
        #expect(rows.map(\.number) == [1, 2, 3, 4])
        #expect(rows[2].isBlank)
    }

    @Test func excelsUnicodeTextIsRead() throws {
        let data = try #require("\u{FEFF}a\tß\n".data(using: .utf16LittleEndian))
        #expect(try CSVText.rows(in: data).map(\.cells) == [["a", "ß"]])
    }

    @Test func aFileThatIsNoTableSaysWhy() {
        #expect(throws: CSVText.Failure.openQuote(row: 2)) { try cells("a\n\"b\nc") }
        #expect(throws: CSVText.Failure.empty) { try cells("\n , \n") }
        #expect(throws: CSVText.Failure.notUnicode) { try CSVText.rows(in: Data([0x61, 0xE9, 0x2C])) }
    }

    @Test(arguments: ["=1+1", "+5", "-3", "@home", "\tx", "'=quoted", "''-", "plain", "'tis", "", "a=b"])
    func theFormulaGuardComesOffAgain(text: String) {
        #expect(FormulaGuard.unguarded(FormulaGuard.guarded(text)) == text)
    }

    @Test func aFormulaIsNeverWrittenAsOne() throws {
        #expect(FormulaGuard.guarded("=HYPERLINK(\"x\")") == "'=HYPERLINK(\"x\")")
        #expect(FormulaGuard.guarded("Rope") == "Rope")
        let data = CSVText.data(of: [["Item"], ["=1+1"], ["-3"], ["Rope"]])
        #expect(try CSVText.rows(in: data).map(\.cells) == [["Item"], ["'=1+1"], ["'-3"], ["Rope"]])
    }
}

@Suite struct CSVTableTests {
    private func table(_ text: String) throws -> CSVTable { try CSVTable(data: Data(text.utf8)) }

    @Test func columnsAreFoundByHeadingInAnyOrder() throws {
        let table = try table("\n PRICE ,bought after,Item\n4, 3 ,Rope\n,,\n5\n")
        #expect(table.lines.map(\.number) == [3, 5])
        #expect(table.lines[0].text(under: "Item") == "Rope")
        #expect(table.lines[0].text(under: "Bought After") == "3")
        #expect(table.has("Price"))
    }

    @Test func anEmptyCellAndAMissingColumnAreTwoThings() throws {
        let line = try #require(try table("Item,Price\nRope\n").lines.first)
        #expect(line.text(under: "Price")?.isEmpty == true)
        #expect(line.text(under: "Level") == nil)
    }

    @Test func unknownHeadingsAreNamedAsTheyAreWritten() throws {
        #expect(try table("Item,My Mood,\nRope,good,").headings(besides: ["item"]) == ["My Mood"])
    }

    @Test func theSameHeadingTwiceIsRefused() {
        #expect(throws: CSVTable.Failure.headingTwice("item")) { try table("Item,item\na,b") }
    }
}
