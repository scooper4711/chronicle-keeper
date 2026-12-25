import Testing
import PublishedAdventures
@testable import ChronicleKeeperKit

/// Starfinder Society's first season is titled in full on paizo.com; the app shows it like every other (#201).
struct ShownTitleTests {
    @Test(arguments: [
        ("Starfinder Society Scenario #1-10: Rites of Rekindling", "#1-10: Rites of Rekindling"),
        ("Starfinder Society Special #6-99: A Made-Up Finale", "Special #6-99: A Made-Up Finale"),
        ("#6-03: Godsrain in a Godless Land", "#6-03: Godsrain in a Godless Land"),
        ("Starfinder Society Roleplaying Guild Guide", "Starfinder Society Roleplaying Guild Guide"),
        ("Starfinder Free RPG Day", "Starfinder Free RPG Day")
    ])
    func showsTheShortForm(title: String, shown: String) {
        #expect(AdventureTitle.shown(title) == shown)
    }

    @Test func keepsPaizosTitleAndShowsTheShortOneWithLevels() {
        let session = SessionFactory.session(
            title: "Starfinder Society Scenario #1-10: Rites of Rekindling",
            summary: "A Starfinder Society Scenario designed for 1st- through 2nd-level characters")
        #expect(session.adventure.title == "Starfinder Society Scenario #1-10: Rites of Rekindling")
        #expect(session.reckoned().titleWithLevels == "#1-10: Rites of Rekindling (1–2)")
    }
}
