import Testing
@testable import ChronicleKeeperKit

struct AdventureRowsTests {
    @Test func aNarrowSectionGetsTwoLinesPerSession() {
        // An iPad mini in portrait with the sidebar open, a narrow iPad window or a narrow Mac window.
        #expect(AdventureRows.fitting(width: 450, isCompactDevice: false) == .twoLines)
        #expect(AdventureRows.fitting(width: 559, isCompactDevice: false) == .twoLines)
    }

    @Test func aWideSectionGetsColumns() {
        #expect(AdventureRows.fitting(width: 560, isCompactDevice: false) == .columns)
        #expect(AdventureRows.fitting(width: 1200, isCompactDevice: false) == .columns)
    }

    @Test func anIPhoneKeepsTwoLinesHoweverWide() {
        #expect(AdventureRows.fitting(width: 800, isCompactDevice: true) == .twoLines)
    }

    @Test func anUnknownWidthFollowsTheDevice() {
        #expect(AdventureRows.fitting(width: nil, isCompactDevice: false) == .columns)
        #expect(AdventureRows.fitting(width: nil, isCompactDevice: true) == .twoLines)
    }
}
