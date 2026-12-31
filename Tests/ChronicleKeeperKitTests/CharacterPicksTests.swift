import CharacterPicks
import Foundation
import Testing

/// Which main window a character picked in "Who can play…?" goes to on the Mac (R3.12).
@MainActor
struct CharacterPicksTests {
    /// What a main window was asked to show.
    @MainActor
    private final class Window {
        let id = UUID()
        private(set) var shown: [String] = []

        func use(_ picks: CharacterPicks) {
            picks.use(id) { self.shown.append($0) }
        }
    }

    private let picks = CharacterPicks()
    private let first = Window()
    private let second = Window()

    @Test func aPickGoesToTheWindowUsedLastAndToNoOther() {
        first.use(picks)
        second.use(picks)
        pickWithoutOpening("123456-2001")
        first.use(picks)
        pickWithoutOpening("123456-2002")

        #expect(second.shown == ["123456-2001"])
        #expect(first.shown == ["123456-2002"])
    }

    @Test func afterTheLastUsedWindowClosesAPickGoesToTheOneBefore() {
        first.use(picks)
        second.use(picks)
        picks.close(second.id)
        pickWithoutOpening("123456-2001")

        #expect(first.shown == ["123456-2001"])
        #expect(second.shown.isEmpty)
    }

    @Test func aWindowThatClosesTakesOutOnlyItself() {
        first.use(picks)
        second.use(picks)
        picks.close(first.id)
        pickWithoutOpening("123456-2001")

        #expect(second.shown == ["123456-2001"])
    }

    @Test func withNoWindowOpenAPickOpensOneThatShowsItOnce() {
        first.use(picks)
        picks.close(first.id)
        var opened = 0
        picks.pick("123456-2001") { opened += 1 }
        #expect(opened == 1)

        second.use(picks)
        second.use(picks)
        #expect(second.shown == ["123456-2001"])
        #expect(first.shown.isEmpty)
    }

    private func pickWithoutOpening(_ character: String) {
        picks.pick(character) { Issue.record("opened a window although one was there") }
    }
}
