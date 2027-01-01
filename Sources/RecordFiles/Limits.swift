import Foundation

/// The values a file may bring into the app. A number the app's own fields would never take can't be meant, and a huge
/// one would overflow what is worked out from it, so its line waits like any other that can't be read.
enum Limits {
    static let quantity = 1...999
    /// No item and no character of the games is above level 30.
    static let itemLevel = 0...30
    static let characterLevel = 1...30
    static let xp: ClosedRange<Decimal> = 0...999
    /// In gold pieces or credits. A thousand purchases of 999 each at this price still add up.
    static let amount: ClosedRange<Decimal> = 0...100_000_000
}
