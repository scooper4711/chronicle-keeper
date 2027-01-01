import Foundation
import RecordFiles
import Testing

@Suite struct NumberTextTests {
    @Test(arguments: [
        ("13.7", "13.7"), ("13,70", "13.7"), ("1,234.50", "1234.5"), ("1.234,50", "1234.5"), ("1,234,567", "1234567"),
        ("0,125", "0.125"), ("1 234,5", "1234.5"), ("1\u{202F}234", "1234"), ("-3", "-3"), ("\u{2212}3.5", "-3.5"),
        (".5", "0.5"), ("7", "7"), ("1234,567", "1234.567"), ("100", "100")
    ])
    func aClearNumberIsRead(text: String, value: String) {
        #expect(NumberText.meaning(of: text) == Decimal(string: value).map(NumberText.Meaning.clear))
    }

    @Test(arguments: ["1,234", "12.500", "-1,000"])
    func aThousandOrAFractionIsAmbiguous(text: String) {
        #expect(NumberText.meaning(of: text) == .ambiguous)
    }

    @Test(arguments: ["", "abc", "1,23,4.5", "1.2.3", ".", "12gp", "1-2", "1,2345,678", "٣"])
    func anythingElseIsNoNumber(text: String) {
        #expect(NumberText.meaning(of: text) == .notANumber)
    }

    @Test func theRestOfTheColumnSettlesIt() {
        #expect(NumberText.decimalMark(of: ["1,234", "0.5"]) == .point)
        #expect(NumberText.decimalMark(of: ["1,234", "0,5"]) == .comma)
        #expect(NumberText.decimalMark(of: ["1,234", "7"]) == nil)
        #expect(NumberText.decimalMark(of: ["0.5", "0,5"]) == nil)
        #expect(NumberText.value(of: "1,234", mark: .point) == 1234)
        #expect(NumberText.value(of: "1,234", mark: .comma) == Decimal(string: "1.234"))
    }
}

@Suite struct DayTextTests {
    @Test(arguments: [
        ("2026-12-31", "2026-12-31"), ("2026/2/4", "2026-02-04"), ("12/31/2026", "2026-12-31"),
        ("31/12/2026", "2026-12-31"), ("4.2.2026", "2026-02-04"), ("3/3/2026", "2026-03-03"),
        ("12/31/26", "2026-12-31"), ("2026-12-31 18:30", "2026-12-31"), ("2026-12-31T18:30:00Z", "2026-12-31"),
        ("2024-02-29", "2024-02-29")
    ])
    func aClearDateIsRead(text: String, day: String) {
        guard case .clear(let read) = DayText.meaning(of: text) else {
            Issue.record("\(text) isn't clear")
            return
        }
        #expect(read.text == day)
    }

    @Test(arguments: [
        "2026-02-30", "2025-02-29", "13/13/2026", "2-13", "#2-13", "3", "", "12/31", "1/2-2026",
        "123/1/2026"
    ])
    func anythingElseIsNoDay(text: String) {
        #expect(DayText.meaning(of: text) == .notADay)
    }

    @Test func theRestOfTheColumnSettlesTheOrder() {
        #expect(DayText.meaning(of: "2/4/2026") == .ambiguous)
        #expect(DayText.order(of: ["2/4/2026", "2/14/2026"]) == .monthFirst)
        #expect(DayText.order(of: ["2/4/2026", "14/2/2026"]) == .dayFirst)
        #expect(DayText.order(of: ["2/4/2026", "2026-12-31"]) == nil)
        #expect(DayText.order(of: ["14/2/2026", "2/14/2026"]) == nil)
        #expect(DayText.day(in: "2/4/2026", order: .monthFirst)?.text == "2026-02-04")
        #expect(DayText.day(in: "2/4/2026", order: .dayFirst)?.text == "2026-04-02")
    }
}
