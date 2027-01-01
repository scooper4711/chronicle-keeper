import ChronicleNumbers
import Testing

/// Counting Chronicles and settling a day's order by their numbers (#308), on plain values.
struct ChronicleNumbersTests {
    private struct Played: Equatable {
        let name: String
        var number: Int?
        var day = 1
    }

    // MARK: - Counting

    @Test func withoutAKnownNumberTheCountStartsAtOne() {
        #expect(ChronicleNumbers.counting([.open, .open, .open]) == [1, 2, 3])
    }

    @Test func theCountGoesOnFromAKnownNumber() {
        #expect(ChronicleNumbers.counting([.known(6), .open, .open]) == [6, 7, 8])
    }

    @Test func aRepeatWithoutAChronicleHasNoNumber() {
        #expect(ChronicleNumbers.counting([.open, .noChronicle, .open]) == [1, nil, 2])
    }

    @Test func aCountedNumberLeavesOutOneThatIsKnownLater() {
        #expect(ChronicleNumbers.counting([.open, .open, .open, .known(2)]) == [1, 3, 4, 2])
    }

    @Test func aLowKnownNumberDoesNotStartTheCountAgain() {
        #expect(ChronicleNumbers.counting([.known(9), .known(3), .open]) == [9, 3, 10])
    }

    @Test func twoKnownNumbersThatAreEqualBothStay() {
        #expect(ChronicleNumbers.counting([.known(4), .known(4), .open]) == [4, 4, 5])
    }

    /// Every mix of known and open over five Chronicles.
    @Test func countedNumbersOnlyRiseAndNeverEqualAKnownOne() {
        let choices: [ChronicleNumbers.Entry] = [.open, .noChronicle, .known(1), .known(2), .known(4)]
        var lists: [[ChronicleNumbers.Entry]] = [[]]
        for _ in 0..<5 { lists = lists.flatMap { list in choices.map { list + [$0] } } }
        for list in lists {
            let numbers = ChronicleNumbers.counting(list)
            let counted = zip(list, numbers).compactMap { $0 == .open ? $1 : nil }
            let known = zip(list, numbers).compactMap { entry, number in entry == .open ? nil : number }
            #expect(counted == Array(Set(counted)).sorted(), "\(list)")
            #expect(Set(counted).isDisjoint(with: known), "\(list)")
        }
    }

    // MARK: - One day's order

    /// The settled order, with "<6" after a session that the numbers put behind Chronicle 6.
    private func settled(_ sessions: [Played]) -> String {
        ChronicleNumbers.settling(sessions, day: \.day, number: \.number)
            .map { $0.session.name + ($0.movedAfter.map { "<\($0)" } ?? "") }.joined(separator: " ")
    }

    @Test func withoutNumbersADayStaysAsItWas() {
        #expect(settled([Played(name: "A"), Played(name: "B"), Played(name: "C")]) == "A B C")
    }

    @Test func twoNumberedSessionsSwapPlacesAndTheLaterSaysWhy() {
        #expect(settled([Played(name: "A", number: 7), Played(name: "B", number: 6)]) == "B A<6")
    }

    @Test func numbersThatAgreeWithTheOrderSayNothing() {
        #expect(settled([Played(name: "A", number: 6), Played(name: "B", number: 7)]) == "A B")
    }

    @Test func oneNumberAloneMovesNothing() {
        #expect(settled([Played(name: "A"), Played(name: "B", number: 1)]) == "A B")
    }

    /// By number C comes before A; by level A comes before B, and B before C.
    @Test func numbersAndLevelsThatGoInACircleStillGiveOneOrder() {
        #expect(settled([Played(name: "A", number: 5), Played(name: "B"), Played(name: "C", number: 4)]) == "C B A<4")
    }

    @Test func equalNumbersKeepTheOrderTheyCameIn() {
        let day = [Played(name: "A", number: 3), Played(name: "B", number: 3), Played(name: "C", number: 2)]
        #expect(settled(day) == "C A<2 B")
    }

    @Test func aNumberNeverMovesASessionToAnotherDay() {
        #expect(settled([Played(name: "A", number: 9), Played(name: "B", number: 1, day: 2)]) == "A B")
    }
}
