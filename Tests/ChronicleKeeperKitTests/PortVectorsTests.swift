import Foundation
import PublishedAdventures
import Testing
@testable import ChronicleKeeperKit

/// Keeps `Tests/PortVectors` in step with what the app works out for the demo account. When a change to the app
/// changes a result on purpose, write them again with `PORT_VECTORS_WRITE=1 swift test --filter PortVectorsTests`
/// and tell the port's owner the commit.
struct PortVectorsTests {
    private static let folder = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "PortVectors")

    private static var writes: Bool { ProcessInfo.processInfo.environment["PORT_VECTORS_WRITE"] == "1" }

    @Test func eachCharactersResultsMatchTheVectors() throws {
        let characters = PortVectors.characters()
        #expect(characters.count == 8)
        // A renumbered or dropped character mustn't leave its old file behind for the port to look for.
        let folder = Self.folder.appending(path: "characters")
        if Self.writes {
            try? FileManager.default.removeItem(at: folder)
        } else {
            let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            #expect(Set(files) == Set(characters.keys.map { "\($0).json" }))
        }
        for (number, vector) in characters {
            try check(vector, file: "characters/\(number).json")
        }
    }

    @Test func whoCanPlayMatchesTheVectors() throws {
        let vectors = PortVectors.whoCanPlay()
        #expect(vectors.count == 3)
        try check(vectors, file: "who-can-play.json")
    }

    /// The levels of made-up adventures, one of each odd kind (#202). Written by hand, unlike the others: the rules
    /// are the file's to say.
    @Test func adventureLevelsMatchTheVectors() throws {
        let data = try Data(contentsOf: Self.folder.appending(path: "adventure-levels.json"))
        let vectors = try JSONDecoder().decode(LevelVectors.self, from: data)
        let table = LevelTable(rows: vectors.table)
        #expect(!vectors.sessions.isEmpty)
        for session in vectors.sessions {
            let adventure = AdventureReference(productID: "", title: session.title, summary: session.summary)
            let levels = AdventureLevels.range(of: adventure, in: Campaign(code: session.campaign), table: table)
            #expect(levels?.lowest == session.lowest && levels?.highest == session.highest, "\(session.why)")
        }
    }

    /// The vectors hold every kind of result the port must get right, so none is missing from the demo.
    @Test func theDemoCoversEveryKindOfResult() {
        let characters = PortVectors.characters().values
        let sessions = characters.flatMap(\.sessions)
        let lines = characters.flatMap { $0.ledger.groups.flatMap(\.lines) }
        #expect(sessions.contains { $0.duplicateOf != nil })
        #expect(sessions.contains { $0.isOutOfLevelRange })
        #expect(sessions.contains { !$0.isReported })
        #expect(Set(sessions.map(\.trackSource)).isSuperset(of: ["inferred", "chronicle", "campaignRule"]))
        #expect(Set(lines.map(\.type)).isSuperset(of: ["earned", "purchase", "sale"]))
        #expect(Set(lines.flatMap { $0.marks ?? [] }.map(\.type)) == ["aboveLevel", "notCommon"])
        #expect(characters.contains { !$0.claimableRewards.isEmpty })
        let eligibilities = Set(PortVectors.whoCanPlay().flatMap(\.candidates).map(\.eligibility))
        #expect(eligibilities == ["eligible", "alreadyPlayed", "outsideLevels"])
    }

    private func check(_ value: some Encodable, file: String) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value) + Data("\n".utf8)
        let url = Self.folder.appending(path: file)
        if Self.writes {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
            return
        }
        let saved = try Data(contentsOf: url)
        #expect(saved == data, "\(file) differs from what the app works out: write the vectors again")
    }
}

private struct LevelVectors: Decodable {
    struct Session: Decodable {
        /// What the case is for.
        let why: String
        /// As paizo.com writes it.
        let title: String
        let campaign: String
        let summary: String
        /// The levels it must give; neither when they aren't known.
        let lowest: Int?
        let highest: Int?
    }

    let table: [AdventureRow]
    let sessions: [Session]
}
