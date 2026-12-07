import Foundation
import Testing
@testable import ChronicleKeeperKit

/// paizo.com lists one day's sessions in the order they were reported, not played (#54): within a day, an adventure
/// for lower levels counts first.
struct SameDayOrderTests {
    private let pathfinder = ProgressCalculator(campaign: .pathfinder2)
    private let day = Date(timeIntervalSince1970: 1_780_000_000)
    private let higher = SessionFactory.session(
        title: "#6-10: Higher", summary: "A Pathfinder Society Scenario designed for 2nd- through 5th-level characters",
        date: Date(timeIntervalSince1970: 1_780_000_000), sessionNumber: 7)
    private let lower = SessionFactory.session(
        title: "#6-11: Lower", date: Date(timeIntervalSince1970: 1_780_000_000), sessionNumber: 8)

    /// Two 4 XP sessions on earlier days, oldest last as paizo.com lists them.
    private var earlier: [PlayedSession] {
        [2, 1].map { number in
            SessionFactory.session(
                title: SessionFactory.scenarioTitle(number), date: day.addingTimeInterval(Double(number - 10) * 86_400),
                sessionNumber: number)
        }
    }

    /// With 8 XP before the day, the 1st–4th level session takes the character to level 2 for the 2nd–5th level
    /// one. paizo.com lists the lower one first, as the newest report, which alone would hold the higher one.
    @Test(arguments: [true, false])
    func aLevelUpDuringTheDayHoldsNoSession(lowerReportedLast: Bool) {
        let sameDay = lowerReportedLast ? [lower, higher] : [higher, lower]
        let history = pathfinder.history(of: sameDay + earlier, settings: CharacterSettings())
        #expect(history.map(\.session.sessionNumber) == [7, 8, 2, 1])
        #expect(history.map(\.levelWhenPlayed) == [2, 1, 1, 1])
        #expect(history.allSatisfy { !$0.isOutOfLevelRange })
    }

    @Test func undatedSessionsKeepTheSitesOrder() {
        let undatedHigher = SessionFactory.session(
            title: "#6-10: Higher", summary: "A Pathfinder Society Scenario designed for 2nd- through 5th-level "
                + "characters", date: nil, sessionNumber: 7)
        let undatedLower = SessionFactory.session(title: "#6-11: Lower", date: nil, sessionNumber: 8)
        let history = pathfinder.history(of: [undatedLower, undatedHigher], settings: CharacterSettings())
        #expect(history.map(\.session.sessionNumber) == [8, 7])
    }
}
