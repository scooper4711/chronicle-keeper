import Foundation
import Testing
@testable import ChronicleKeeperDemo
@testable import ChronicleKeeperKit

/// A character's sessions for the tests of R2.12 and R5.12: each one a day after the last, played unless it says GM.
enum DuplicateFactory {
    static let number = UnreportedFactory.valeria

    static func session(_ title: String, day: Int, isGameMaster: Bool = false) -> PlayedSession {
        SessionFactory.session(
            title: title,
            points: SessionPoints(achievementPoints: 4, gmCredits: isGameMaster ? 1 : 0, campaign: .pathfinder2),
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day)
    }

    static func record(
        _ sessions: [PlayedSession], settings: CharacterSettings = CharacterSettings()
    ) -> CharacterRecord {
        CharacterRoster(
            summaries: [UnreportedFactory.summary()], sessions: sessions, settings: [number: settings]
        ).characters[0]
    }

    /// The session paizo.com listed on that day.
    static func progress(on day: Int, of record: CharacterRecord) -> SessionProgress? {
        record.sessions.first { $0.session.sessionNumber == day && $0.isReported }
    }
}

struct DuplicateCreditTests {
    private typealias Factory = DuplicateFactory

    @Test func aGMCreditAfterPlayingIsADuplicate() throws {
        let record = Factory.record([
            Factory.session("#6-08: Upon Wheels and Rime", day: 1),
            Factory.session("#6-10: Once in Whispers", day: 2),
            Factory.session("#6-08: Upon Wheels and Rime", day: 3, isGameMaster: true)])
        let first = try #require(Factory.progress(on: 1, of: record))
        let repeated = try #require(Factory.progress(on: 3, of: record))
        #expect(first.counts && Factory.progress(on: 2, of: record)?.counts == true)
        #expect(repeated.duplicate == DuplicateCredit(earlierSessionID: first.id, earlierDate: first.date))
        #expect(repeated.xpLost == repeated.xp && repeated.xp == 4)
        #expect(repeated.totalXP == 8)
        #expect(record.level.xp == 8)
    }

    /// Ryo Mousehunter's #6-03: GM credit first, then played. The first copy counts, whichever way it was earned.
    @Test func playingAfterAGMCreditIsADuplicate() throws {
        let record = Factory.record([
            Factory.session("#6-03: Godsrain in a Godless Land", day: 1, isGameMaster: true),
            Factory.session("#6-03: Godsrain in a Godless Land - [Some Con] PFS #6-03: Godsrain", day: 2)])
        #expect(Factory.progress(on: 1, of: record)?.counts == true)
        #expect(Factory.progress(on: 2, of: record)?.counts == false)
        #expect(record.level.xp == 4)
    }

    /// Drul Goodboy's three GM credits for the same intro: intros are held to the rule too, so only the first counts.
    @Test func anIntroCountsOnce() {
        let record = Factory.record([
            Factory.session("Intro to the Year of Battle’s Spark—Enough is Enough", day: 1, isGameMaster: true),
            Factory.session("Intro to the Year of Battle’s Spark—Enough is Enough", day: 2, isGameMaster: true),
            Factory.session("Intro to the Year of Battle’s Spark—Enough is Enough", day: 3, isGameMaster: true)])
        #expect(record.sessions.map(\.session.sessionNumber) == [3, 2, 1])
        #expect(record.sessions.map { $0.counts } == [false, false, true])
    }

    /// The Repeatable tag lets a player replay with another character, not earn the Chronicle twice.
    @Test func aBountyCountsOnce() {
        let record = Factory.record([
            Factory.session("Pathfinder Bounty #21: The Clockwork Hound", day: 1),
            Factory.session("Pathfinder Bounty #21: The Clockwork Hound", day: 2)])
        #expect(Factory.progress(on: 2, of: record)?.counts == false)
    }

    /// A title with its number and one without are the same adventure, as "Who can play…?" matches them.
    @Test func aNumberedAndAnUnnumberedTitleAreOneAdventure() {
        let record = Factory.record([
            Factory.session("Pathfinder Quest (Series 2) #19: The Elsewhere Feast", day: 1),
            Factory.session("The Elsewhere Feast", day: 2, isGameMaster: true)])
        #expect(Factory.progress(on: 2, of: record)?.counts == false)
    }

    /// An undated session sorts as the oldest for want of a date; the dated copy is still the one that counts.
    @Test func aDatedCopyCountsAheadOfAnUndatedOne() throws {
        let undated = SessionFactory.session(title: "#6-08: Upon Wheels and Rime", date: nil, sessionNumber: 2,
                                             eventCode: "")
        let record = Factory.record([Factory.session("#6-08: Upon Wheels and Rime", day: 1), undated])
        let dated = try #require(Factory.progress(on: 1, of: record))
        #expect(dated.counts)
        #expect(Factory.progress(on: 2, of: record)?.duplicate?.earlierSessionID == dated.id)
    }

    /// A repeat whose XP is 0 still says it doesn't count.
    @Test func aRepeatWithNoXPSaysItIsNotCounted() throws {
        let homebrew = { (day: Int) in
            SessionFactory.session(
                title: "A Homebrew Evening", summary: "",
                points: SessionPoints(achievementPoints: 0, gmCredits: 0, campaign: .pathfinder2),
                date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day)
        }
        let repeated = try #require(Factory.progress(on: 2, of: Factory.record([homebrew(1), homebrew(2)])))
        #expect(repeated.xp == 0 && !repeated.counts)
        #expect(SessionCaption.text(for: repeated, showsReputation: false).hasSuffix("0 XP (not counted)"))
    }

    @Test func differentAdventuresAndOtherCharactersAreNoDuplicates() {
        let other = SessionFactory.session(
            title: "#6-08: Upon Wheels and Rime", sessionNumber: 9, characterName: "Pip Underbough",
            playerNumber: UnreportedFactory.pip)
        let roster = CharacterRoster(
            summaries: UnreportedFactory.characters,
            sessions: [Factory.session("#6-08: Upon Wheels and Rime", day: 1),
                       Factory.session("#6-09: Tides of the Glass Sea", day: 2), other])
        #expect(roster.characters.allSatisfy { $0.sessions.allSatisfy { $0.counts } })
    }

    /// An unreported sheet of an adventure paizo.com already lists for the character: the reported one counts.
    @Test func anUnreportedSheetOfAnAdventureAlreadyCreditedIsADuplicate() throws {
        let settings = UnreportedFactory.settings(["a": UnreportedFactory.reading(code: "6-08")])
        let record = Factory.record([Factory.session("#6-08: Upon Wheels and Rime", day: 1)], settings: settings)
        let sheet = try #require(record.sessions.first { !$0.isReported })
        #expect(sheet.duplicate?.earlierSessionID == Factory.progress(on: 1, of: record)?.id)
        #expect(record.level.xp == 4)
    }

    @Test func theDemoShowsADuplicate() {
        let roster = CharacterRoster(summaries: DemoAccount.characters, sessions: DemoAccount.sessions)
        let pip = roster.characters.first { $0.name == "Pip Underbough" }
        #expect(pip?.sessions.filter { !$0.counts }.map(\.session.adventure.title) == ["#6-02: The Lantern Fair"])
    }
}

/// A duplicate's gold, access and words (R5.12).
struct DuplicateWealthTests {
    private typealias Factory = DuplicateFactory

    private let record = Factory.record([
        Factory.session("#6-08: Upon Wheels and Rime", day: 1),
        Factory.session("#6-08: Upon Wheels and Rime", day: 2, isGameMaster: true)])

    @Test func theLedgerShowsADuplicatesGoldWithoutCountingIt() throws {
        var settings = CharacterSettings()
        let keys = record.sessions.map(\.session.keyWithinCharacter)
        for key in keys { settings.wealth.earned[key] = 1_000 }
        let ledger = WealthLedger(record: Factory.record(record.sessions.map(\.session), settings: settings))
        let repeated = try #require(ledger.groups.first { group in
            if case .session(let progress) = group.place { return !progress.counts }
            return false
        })
        #expect(repeated.lines[0].entry == .notCounted(1_000))
        #expect(repeated.lines[0].amount == 0 && repeated.lines[0].id == "earned")
        #expect(ledger.balance == 1_500 + 1_000)
    }

    @Test func aDuplicateWithoutGoldIsntMissingAny() {
        let ledger = WealthLedger(record: record)
        #expect(ledger.adventuresWithoutGold == 1)
    }

    @Test func aDuplicatesSheetGivesNoAccess() throws {
        let roster = CharacterRoster(
            summaries: [UnreportedFactory.summary()], sessions: record.sessions.map(\.session))
        let buyer = roster.characters[0]
        let options = AccessLinkOptions(roster: roster, buyer: buyer, kind: .chronicle).groups
        #expect(options.flatMap(\.options).count == 1)
        let index = AccessLinkIndex(characters: roster.characters)
        let repeated = try #require(buyer.sessions.first { !$0.counts })
        let first = try #require(buyer.sessions.first { $0.counts })
        #expect(!index.isCounted(AccessLink(session: repeated.session, of: buyer)))
        #expect(index.isCounted(AccessLink(session: first.session, of: buyer)))
    }

    @Test func theWordsSayWhenItWasPlayedAndWhatAReplayDoes() throws {
        let repeated = try #require(record.sessions.first { !$0.counts })
        let duplicate = try #require(repeated.duplicate)
        let day = try #require(duplicate.earlierDate.day).formatted(date: .abbreviated, time: .omitted)
        #expect(DuplicateText.caption(duplicate, isReplayed: false) == "Already played \(day) · needs a Replay")
        #expect(DuplicateText.caption(duplicate, isReplayed: true) == "Replay of \(day)")
        let explanation = DuplicateText.explanation(duplicate, isReplayed: false)
        #expect(explanation.hasPrefix("This character has already played this adventure, on \(day). It counts only"))
        #expect(explanation.contains("contact Paizo"))
        #expect(DuplicateText.explanation(duplicate, isReplayed: true).contains("A Replay covers this session"))
        let undated = DuplicateCredit(earlierSessionID: "", earlierDate: SessionDate(day: nil))
        #expect(DuplicateText.caption(undated, isReplayed: false)
            == "Already played an undated session · needs a Replay")
        #expect(SessionCaption.text(for: repeated, showsReputation: false) == "Scenario · 4 XP (not counted)")
        let link = AccessLink(session: repeated.session, of: record)
        #expect(DuplicateText.uncountedLink(link).hasPrefix("Valeria Stonebrook's Chronicle Sheet for #6-08"))
    }
}

/// One product can hold several adventures, each with its own Chronicle (R2.12): the Beginner Box's two halves.
struct OneProductTwoAdventuresTests {
    private let box = "Pathfinder Beginner Box (Remastered Edition) - Pathfinder Beginner Box: Menace Under Otari"

    private func session(_ title: String, day: Int) -> PlayedSession {
        SessionFactory.session(
            title: title,
            points: SessionPoints(achievementPoints: 8, gmCredits: 1, campaign: .pathfinder2),
            date: Date(timeIntervalSince1970: 1_780_000_000 + Double(day) * 86_400), sessionNumber: day,
            productID: "btq026dl")
    }

    /// Stephen's Ryo Mousehunter: GM credit for the Upper Dungeon, then for the Lower Dungeon.
    @Test func theBeginnerBoxsHalvesAreTwoAdventures() {
        let record = DuplicateFactory.record([session("\(box) - Upper Dungeon", day: 1),
                                              session("\(box) - Lower Dungeon", day: 2)])
        #expect(record.sessions.allSatisfy { $0.duplicate == nil && $0.counts })
    }

    @Test func oneHalfTwiceIsARepeat() {
        let record = DuplicateFactory.record([session("\(box) - Upper Dungeon", day: 1),
                                              session("\(box) - Upper Dungeon", day: 2)])
        #expect(record.sessions.filter { $0.duplicate != nil }.count == 1)
    }

    @Test func whoCanPlayListsTheHalvesApart() {
        let upper = session("\(box) - Upper Dungeon", day: 1)
        let entries = AdventureCatalog(sessions: [upper, session("\(box) - Lower Dungeon", day: 2)]).entries
        #expect(entries.count == 2)
        let lower = try? #require(entries.first { $0.title.hasSuffix("Lower Dungeon") })
        #expect(lower?.matches(upper) == false)
    }

    @Test func aRetitledScenarioIsStillOneAdventure() {
        let first = SessionFactory.session(title: "#6-03: Godsrain in a Godless Land", productID: "same")
            .adventureEntry
        let second = SessionFactory.session(title: "#6-03: Godsrain in a Godless Land (Remastered)", productID: "same")
            .adventureEntry
        #expect(first.isSameAdventure(as: second))
    }
}
