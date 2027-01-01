import Foundation
import struct OrganizedPlay.CatalogError
import Testing
@testable import ChronicleKeeperAccount
@testable import ChronicleKeeperKit

/// A scenario the way Warhorn's API answers with it.
struct Listed: Sendable {
    var name: String
    var campaign: String? = "PFS2"
    var levels: [Int?] = [1, 4]
    var tags: [String] = []
    var isCustom = false
    var cover: String?

    var json: [String: Any] {
        [
            "name": name, "minLevel": levels[0] ?? NSNull(), "maxLevel": levels[1] ?? NSNull(), "isCustom": isCustom,
            "coverArtUrl": cover ?? NSNull(), "campaign": campaign.map { ["code": $0] } ?? NSNull(),
            "tags": tags.map { ["name": $0] }
        ]
    }

    /// The entry the app makes of it, found by a search; nil when the search leaves it out.
    func entry() async throws -> AdventureEntry? {
        let stub = WarhornStub()
        stub.answer("Anything", pages: [[self]])
        let campaigns: [Campaign] = [.pathfinder1, .pathfinder2, .starfinder1, .starfinder2]
        return try await WarhornSearch(http: stub).adventures(matching: "Anything", in: campaigns).adventures.first
    }
}

/// Stands in for warhorn.net: answers each search text with its pages, and records what was asked.
private final class WarhornStub: HTTPClient, @unchecked Sendable {
    struct Asked: Equatable {
        let text: String
        let after: String?
    }

    private let lock = NSLock()
    private var pages: [String: [[Listed]]] = [:]
    private var asked: [Asked] = []
    private var sent: [URLRequest] = []
    var status = 200
    /// Every page claims another one follows, as a search with endless matches would.
    var isEndless = false
    /// The whole answer, instead of the pages.
    var reply: Data?

    func answer(_ text: String, pages: [[Listed]]) {
        lock.withLock { self.pages[text] = pages }
    }

    var questions: [Asked] { lock.withLock { asked } }
    var requests: [URLRequest] { lock.withLock { sent } }

    func send(_ request: URLRequest) async throws -> HTTPResponse {
        let body = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        let variables = body?["variables"] as? [String: Any] ?? [:]
        let question = Asked(text: variables["query"] as? String ?? "", after: variables["after"] as? String)
        let listed = lock.withLock { () -> [[Listed]] in
            asked.append(question)
            sent.append(request)
            return pages[question.text] ?? [[]]
        }
        if let reply { return HTTPResponse(data: reply, statusCode: status) }
        let index = Int(question.after ?? "0") ?? 0
        let hasNext = isEndless || index + 1 < listed.count
        let reply: [String: Any] = ["data": ["globalScenarios": [
            "nodes": listed[min(index, listed.count - 1)].map(\.json),
            "pageInfo": ["hasNextPage": hasNext, "endCursor": "\(index + 1)"]
        ]]]
        return HTTPResponse(data: try JSONSerialization.data(withJSONObject: reply), statusCode: status)
    }
}

struct WarhornScenarioTests {
    @Test func aScenarioBecomesAnAdventure() async throws {
        let listed = Listed(
            name: "PFS2 6-04: An Enkindled Carnival", levels: [3, 6], tags: ["Metaplot"],
            cover: "https://cdn.paizo.com/cover.jpg")
        let entry = try #require(try await listed.entry())
        #expect(entry.title == "#6-04: An Enkindled Carnival")
        #expect(entry.code == "6-04")
        #expect(entry.campaign == .pathfinder2)
        #expect(entry.kind == .scenario)
        #expect(entry.levelRange == LevelRange(lowest: 3, highest: 6))
        #expect(!entry.isRepeatable)
        #expect(entry.coverArt == URL(string: "https://cdn.paizo.com/cover.jpg"))
    }

    @Test func aCoverKeptOutsidePaizoAndWarhornIsLeftOut() async throws {
        let listed = Listed(name: "PFS2 6-04: An Enkindled Carnival", cover: "https://i.imgur.com/cover.png")
        let adventure = try #require(try await listed.entry())
        #expect(adventure.coverArt == nil)
    }

    @Test(arguments: [
        ("PF2 Bounty 10: Hillcross Roundup", "Bounty #10: Hillcross Roundup"),
        ("PFS2 Quest (Series 2) #14: The Swordlord’s Challenge", "Quest (Series 2) #14: The Swordlord’s Challenge"),
        ("PFS2 Intro 1: The Second Confirmation", "Intro #1: The Second Confirmation"),
        ("SF1 One-Shot #1: Band on the Run", "One-Shot #1: Band on the Run"),
        ("PFS Special: Ruins of Bonekeep, Level 1: The Silent Grave",
         "Special: Ruins of Bonekeep, Level 1: The Silent Grave"),
        ("PFS1 4-EX: Day of the Demon", "#4-EX: Day of the Demon"),
        ("SFS1 1-16: Dreaming of the Future", "#1-16: Dreaming of the Future"),
        ("Pathfinder Beginner Box: Secrets of the Unlit Star", "Pathfinder Beginner Box: Secrets of the Unlit Star")
    ])
    func spellsTitlesTheWayTheSessionsTabDoes(name: String, title: String) async throws {
        let campaign = ["PFS1", "SFS1"].first(where: name.hasPrefix) ?? "PFS2"
        #expect(try await Listed(name: name, campaign: campaign).entry()?.title == title)
    }

    @Test func readsTheCodeAndKindOfQuestsAndBounties() async throws {
        let bounty = try #require(try await Listed(name: "PF2 Bounty 10: Hillcross Roundup", levels: [1, 1]).entry())
        let listed = Listed(name: "PFS2 Quest (Series 2) #14: The Swordlord’s Challenge", tags: ["Repeatable"])
        let quest = try #require(try await listed.entry())
        #expect(bounty.code == "Bounty 10")
        #expect(bounty.kind == .bounty)
        #expect(bounty.isRepeatable)
        #expect(bounty.levelRange?.displayText == "Level 1")
        #expect(quest.code == "Quest 14")
        #expect(quest.kind == .questSeries2)
        #expect(quest.isRepeatable)
        let played = SessionFactory.session(title: "Pathfinder Quest (Series 2) #14: The Swordlord’s Challenge")
        #expect(quest.matches(played))
    }

    @Test(arguments: [
        ("#7-01: Intro: Year of Battle's Spark", AdventureKind.scenario),
        ("Intro #1: The Second Confirmation", .scenario),
        ("Quest #9: Wayfinder Origins", .questSeries1),
        ("Bounty #10: Hillcross Roundup", .bounty),
        ("Adventure: The Fall of Plaguestone, Part 2: The Ranger's Request", .adventure),
        ("AP 175: Quest for the Frozen Flame, Part 1: Broken Tusk Moon", .adventure),
        ("Mod: We Be Goblins!", .adventure),
        ("One-Shot #1: Sundered Waves", .other)
    ])
    func tellsAPublishedAdventuresKindFromItsTitle(title: String, kind: AdventureKind) {
        #expect(AdventureClassifier.kind(ofPublished: title) == kind)
    }

    @Test(arguments: [
        Listed(name: "PFS 6-04: Beacon Below - subtier 7-8", isCustom: true),
        Listed(name: "DDAL-DRW-09 Vile Bounty", campaign: "DDAL"),
        Listed(name: "#6-04 Bacon Below", campaign: nil),
        Listed(name: "PFS2: Scenario Pending"),
        Listed(name: "SFS2 Infinite Scenario (L1-2)", campaign: "SFS2")
    ])
    func leavesOutWhatPaizoDidNotPublish(listed: Listed) async throws {
        #expect(try await listed.entry() == nil)
    }

    @Test(arguments: [
        ([5, nil], "Level 5"), ([nil, 3], "Level 3"), ([nil, nil], ""), ([0, 0], ""), ([5, 2], "Levels 2–5")
    ])
    func readsLevelsEvenWhenOnlyOneIsGiven(levels: [Int?], text: String) async throws {
        let adventure = try #require(try await Listed(name: "PFS2 1-00: A", levels: levels).entry())
        #expect((adventure.levelRange?.displayText ?? "") == text)
    }

    @Test(arguments: [
        (#"{"errors":[{"message":"Query has complexity of 6505"}]}"#, "Query has complexity of 6505"),
        ("<html>", "the answer isn't the one the app expects"), ("{}", "the answer has no scenarios")
    ])
    func anAnswerWithoutScenariosFailsWithItsReason(reply: String, reason: String) async {
        let stub = WarhornStub()
        stub.reply = Data(reply.utf8)
        await #expect(throws: CatalogError(operation: "Searching Warhorn's catalog", reason: reason)) {
            try await WarhornSearch(http: stub).adventures(matching: "Carnival", in: [.pathfinder2])
        }
    }
}

struct WarhornSearchTests {
    private let carnival = Listed(name: "PFS2 6-04: An Enkindled Carnival", levels: [3, 6])
    private let submerged = Listed(name: "SFS1 6-04: Secrets Long Submerged", campaign: "SFS1", levels: [9, 12])

    @Test(arguments: [
        ("6-04", ["PFS2 6-04", "SFS1 6-04"]),
        (" #6–0 ", ["PFS2 6-0", "SFS1 6-0"]),
        ("10-", ["PFS2 10-", "SFS1 10-"]),
        ("Carnival", ["Carnival"]),
        ("Quest #14", ["Quest #14"]),
        ("ca", []),
        ("", [])
    ])
    func asksForANumberUnderEachCampaignsCode(typed: String, asked: [String]) async throws {
        let stub = WarhornStub()
        _ = try await WarhornSearch(http: stub).adventures(matching: typed, in: [.pathfinder2, .starfinder1])
        #expect(stub.questions.map(\.text).sorted() == asked)
    }

    @Test func findsANumberInEveryCampaign() async throws {
        let stub = WarhornStub()
        stub.answer("PFS2 6-04", pages: [[carnival, Listed(name: "PFS2 6-04 at our store", isCustom: true)]])
        stub.answer("SFS1 6-04", pages: [[submerged]])
        let found = try await WarhornSearch(http: stub)
            .adventures(matching: "6-04", in: [.starfinder1, .pathfinder2, .other("Homebrew")])
        #expect(found.adventures.map(\.title) == ["#6-04: An Enkindled Carnival", "#6-04: Secrets Long Submerged"])
        #expect(found.isComplete)
        #expect(Set(stub.questions.map(\.text)) == ["PFS2 6-04", "SFS1 6-04"])
    }

    @Test func sendsAGraphQLQueryForAHundredScenarios() async throws {
        let stub = WarhornStub()
        _ = try await WarhornSearch(http: stub).adventures(matching: "Carnival", in: [.pathfinder2])
        let request = try #require(stub.requests.first)
        let body = try #require(try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
        #expect(request.url?.absoluteString == "https://warhorn.net/graphql")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        // So the app's own client names the app, as it does for every request (`URLSessionHTTPClientTests`).
        #expect(request.value(forHTTPHeaderField: "User-Agent") == nil)
        #expect((body["query"] as? String)?.contains("globalScenarios(query: $query") == true)
        #expect((body["variables"] as? [String: Any])?["first"] as? Int == 100)
    }

    @Test func readsEveryPageAndKeepsOnlyTheChosenCampaigns() async throws {
        let stub = WarhornStub()
        stub.answer("Carnival", pages: [
            [Listed(name: "Carnival of Tears", campaign: "DDAL")], [carnival, carnival],
            [Listed(name: "SFS1 2-02: Carnival Station", campaign: "SFS1")]
        ])
        let found = try await WarhornSearch(http: stub).adventures(matching: "Carnival", in: [.pathfinder2])
        #expect(found.adventures.map(\.title) == ["#6-04: An Enkindled Carnival"])
        #expect(found.isComplete)
        #expect(stub.questions.map(\.after) == [nil, "1", "2"])
    }

    /// Warhorn's own spelling of a title changes now and then, and the old entry can stay.
    @Test func aNumberListedUnderTwoTitlesShowsOnce() async throws {
        let stub = WarhornStub()
        stub.answer("PFS2 6-04", pages: [[Listed(name: "PFS2 6-04: The Enkindled Carnival"), carnival]])
        let found = try await WarhornSearch(http: stub).adventures(matching: "6-04", in: [.pathfinder2])
        #expect(found.adventures.map(\.title) == ["#6-04: An Enkindled Carnival"])
    }

    /// Which title is right nobody knows, so neither one's levels count (#202).
    @Test func aNumberWithTwoTitlesAndDifferentLevelsHasNone() async throws {
        let stub = WarhornStub()
        stub.answer("PFS2 6-04", pages: [[
            Listed(name: "PFS2 6-04: The Enkindled Carnival", levels: [5, 8]), carnival,
            Listed(name: "PFS2 6-05: Another", levels: [1, 4])
        ]])
        let found = try await WarhornSearch(http: stub).adventures(matching: "6-04", in: [.pathfinder2])
        #expect(found.adventures.map(\.levelRange) == [nil, LevelRange(lowest: 1, highest: 4)])
    }

    @Test func stopsReadingACommonWordAndSaysThereIsMore() async throws {
        let stub = WarhornStub()
        stub.isEndless = true
        stub.answer("the", pages: [[carnival]])
        let found = try await WarhornSearch(http: stub).adventures(matching: "the", in: [.pathfinder2])
        #expect(!found.isComplete)
        #expect(found.adventures.count == 1)
        #expect(stub.questions.count == 15)
    }

    @Test func asksNothingForTooLittleTextOrOtherCampaigns() async throws {
        let stub = WarhornStub()
        let catalog = WarhornSearch(http: stub)
        #expect(try await catalog.adventures(matching: "ca", in: [.pathfinder2]) == .none)
        #expect(try await catalog.adventures(matching: "Carnival", in: [.other("Homebrew")]) == .none)
        #expect(try await catalog.adventures(matching: "6-04", in: []) == .none)
        #expect(stub.questions.isEmpty)
    }

    @Test(arguments: [
        (500, "Warhorn answered with HTTP 500"), (429, "Warhorn is asking the app to slow down for a few minutes")
    ])
    func aRefusalFailsWithItsReason(status: Int, reason: String) async {
        let stub = WarhornStub()
        stub.status = status
        await #expect(throws: CatalogError(operation: "Searching Warhorn's catalog", reason: reason)) {
            try await WarhornSearch(http: stub).adventures(matching: "Carnival", in: [.pathfinder2])
        }
    }

    @Test func saysWhyThePublishedAdventuresAreMissing() {
        let offline = AdventureSearchFailure.text(for: URLError(.notConnectedToInternet))
        let refused = AdventureSearchFailure.text(
            for: CatalogError(operation: "Searching Warhorn's catalog", reason: "Warhorn answered with HTTP 500"))
        #expect(offline == "You are not connected to the internet, so only your own adventures are listed.")
        #expect(refused == "The published adventures couldn't be searched (Warhorn answered with HTTP 500), "
            + "so only your own are listed.")
        #expect(AdventureSearchFailure.text(for: URLError(.timedOut)).contains("couldn't be searched"))
        #expect(AdventureSearchFailure.text(for: URLError(.networkConnectionLost)).contains("couldn't be searched"))
    }
}

/// Warhorn and the pacing tests know no sessions.
extension WarhornStub {
    func freshSession() -> HTTPClient { self }
    func forgetSession() async { /* No cookies to drop. */ }
}
