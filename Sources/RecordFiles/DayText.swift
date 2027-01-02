import Foundation

/// A day in the calendar, without a time or a time zone.
public struct CalendarDay: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Nil when there is no such day.
    public init?(year: Int, month: Int, day: Int) {
        let isLeap = year.isMultiple(of: 4) && !year.isMultiple(of: 100) || year.isMultiple(of: 400)
        let lengths = [31, isLeap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        guard (1900...2999).contains(year), (1...12).contains(month), (1...lengths[month - 1]).contains(day)
        else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// "2026-12-31", as the files write it.
    public var text: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public static func < (one: CalendarDay, other: CalendarDay) -> Bool {
        (one.year, one.month, one.day) < (other.year, other.month, other.day)
    }
}

/// Dates as people and spreadsheets write them. 2/4/2026 is February 4 to some and April 2 to others, so it is
/// settled by the rest of its column or asked about, never guessed.
public enum DayText {
    public enum Order: String, Hashable, Codable, Sendable {
        case monthFirst, dayFirst
    }

    public enum Meaning: Hashable, Sendable {
        case clear(CalendarDay)
        case ambiguous
        case notADay
    }

    public static func meaning(of text: String) -> Meaning {
        guard let parts = Parts(text) else { return .notADay }
        if let day = parts.yearFirst { return .clear(day) }
        switch (parts.day(.monthFirst), parts.day(.dayFirst)) {
        case (nil, nil): return .notADay
        case (let day?, nil), (nil, let day?): return .clear(day)
        case (let one?, let other?): return one == other ? .clear(one) : .ambiguous
        }
    }

    /// The order that the clear dates of a column show; nil when none shows it, or they disagree.
    public static func order(of column: [String]) -> Order? {
        let orders = Set(column.compactMap { text -> Order? in
            guard let parts = Parts(text), parts.yearFirst == nil else { return nil }
            switch (parts.day(.monthFirst), parts.day(.dayFirst)) {
            case (_?, nil): return .monthFirst
            case (nil, _?): return .dayFirst
            default: return nil
            }
        })
        return orders.count == 1 ? orders.first : nil
    }

    /// The day when a date without the year in front is written in this order.
    public static func day(in text: String, order: Order) -> CalendarDay? {
        guard let parts = Parts(text) else { return nil }
        return parts.yearFirst ?? parts.day(order)
    }

    /// The three numbers of a date. A time behind it is left out.
    private struct Parts {
        let yearFirst: CalendarDay?
        private let first: Int
        private let second: Int
        private let year: Int
        /// 31.12.2026: with points, the day always comes first.
        private let hasPoints: Bool

        init?(_ text: String) {
            guard let match = text.firstMatch(of: /^\s*(\d{1,4})([-\/.])(\d{1,2})\2(\d{1,4})(?:[T ,].*)?$/),
                  let one = Int(match.1), let two = Int(match.3), let three = Int(match.4) else { return nil }
            let isYearFirst = match.1.count == 4
            guard isYearFirst || match.1.count <= 2 && [2, 4].contains(match.4.count) else { return nil }
            yearFirst = isYearFirst ? CalendarDay(year: one, month: two, day: three) : nil
            if isYearFirst, yearFirst == nil { return nil }
            (first, second) = (one, two)
            year = match.4.count == 2 ? 2000 + three : three
            hasPoints = match.2 == "."
        }

        func day(_ order: Order) -> CalendarDay? {
            switch order {
            case .monthFirst: hasPoints ? nil : CalendarDay(year: year, month: first, day: second)
            case .dayFirst: CalendarDay(year: year, month: second, day: first)
            }
        }
    }
}
