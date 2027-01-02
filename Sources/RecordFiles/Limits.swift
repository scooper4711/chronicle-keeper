import ChronicleKeeperKit
import Foundation

/// The values a file may bring into the app. A number the app's own fields would never take can't be meant, and a huge
/// one would overflow what is worked out from it, so its line waits like any other that can't be read.
enum Limits {
    /// No character of the games is above level 30.
    static let characterLevel = 1...30
    static let xp: ClosedRange<Decimal> = 0...999
    /// In gold pieces or credits.
    static let amount: ClosedRange<Decimal> = 0...Decimal(Money.largestAmount)
    /// The longest text of a purchase, in bytes of UTF-8, as it is stored: one letter can be many bytes. A name takes
    /// far less; a longer text is a note in the wrong column, or a broken file.
    static let textBytes = 500
}
