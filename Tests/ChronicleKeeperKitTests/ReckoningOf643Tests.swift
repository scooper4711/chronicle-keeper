import Foundation
import PublishedAdventures
import Testing
@testable import ChronicleKeeperKit

/// Without the table of levels, the reckoning is what build 643 made of the same sessions: what the notice about new
/// levels compares with (#202). The lines were written by 643's own code.
struct ReckoningOf643Tests {
    private static let of643 = [
        "#6-06 at 1: 0 lost, 4 in all",
        "#6-08 at 1: 0 lost, 8 in all",
        "#5-19 at 1: 0 lost, 12 in all",
        "#6-10 at 2: 0 lost, 28 in all",
        "#6-05 at 2: 0 lost, 16 in all",
        "#6-18 at 2: 4 lost, 32 in all, waits for 9",
        "#6-09 at 2: 0 lost, 20 in all",
        "#6-11 at 2: 0 lost, 24 in all",
        "#5-01 at 3: 0 lost, 32 in all"
    ]

    @Test func theEmptyTableGivesWhatBuild643Gave() {
        #expect(Self.lines(ProgressCalculator(campaign: .pathfinder2, table: .empty)) == Self.of643)
    }

    @Test func theAppsTableChangesThem() {
        #expect(Self.lines(ProgressCalculator(campaign: .pathfinder2)) != Self.of643)
    }

    /// Sessions of adventures with and without a description, on one day too, with marks and choices among them.
    private static func lines(_ calculator: ProgressCalculator) -> [String] {
        let described = "A Pathfinder Society Scenario designed for 1st- through 4th-level characters"
        let higher = "A Pathfinder Society Scenario designed for 3rd- through 6th-level characters"
        let played = [
            session(1, "#6-06: A Scenario"), session(2, "#6-08: A Scenario", described),
            session(2, "#5-19: A Scenario"), session(3, "#6-10: A Scenario", higher),
            session(4, "#6-05: A Scenario", described), session(5, "#6-18: A Scenario"),
            session(6, "#6-09: A Scenario", described), session(7, "#6-11: A Scenario", described),
            session(8, "#5-01: A Scenario")
        ]
        var settings = CharacterSettings()
        settings.wealth.pregenLevels[played[5].keyWithinCharacter] = 9
        settings.wealth.creditTimings[played[2].keyWithinCharacter] = "whenPlayed"
        return calculator.history(of: played.reversed(), settings: settings).reversed().map { progress in
            let waits = progress.waitsForLevel.map { ", waits for \($0)" } ?? ""
            return "\(progress.session.adventure.title.prefix(5)) at \(progress.levelWhenPlayed): "
                + "\(XPText.of(progress.xpLost)) lost, \(XPText.of(progress.totalXP)) in all\(waits)"
        }
    }

    private static func session(_ day: Int, _ title: String, _ summary: String = "") -> PlayedSession {
        SessionFactory.session(
            title: title, summary: summary,
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), eventCode: "\(title.prefix(5))")
    }
}
