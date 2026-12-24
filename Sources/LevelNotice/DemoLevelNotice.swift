import ChronicleKeeperKit
import Foundation

/// A session for the demo account that brings the notice up, for its UI test: paizo.com gives no levels, and the
/// adventure's number is one the table knows as for levels 3 to 6. The title is made up.
public enum DemoLevelNotice {
    public static let sessions: [PlayedSession] = {
        var fields = PlayedSessionFields()
        fields.date = Date(timeIntervalSince1970: 1_794_000_000)
        fields.gameMaster = "Imaginary GM"
        fields.adventure = AdventureReference(productID: "", title: "#6-06: The Glass Orchard", summary: "")
        fields.points = SessionPoints(achievementPoints: 4, gmCredits: 0, campaign: .pathfinder2)
        fields.eventCode = "90099"
        fields.eventName = "Demo Game Day"
        fields.sessionNumber = 99
        fields.playerNumber = "\(DemoAccount.playerNumber)-2002"
        fields.characterName = "Pip Underbough"
        fields.reputation = 4
        return [PlayedSession(fields: fields)]
    }()
}
