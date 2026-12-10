import Foundation
import Testing
@testable import ChronicleKeeperKit

struct CoverFinderTests {
    private static let kingInThorns = "#2-00: The King in Thorns - [PaizoCon 2024] PFS(2ed) #2-00: The King in Thorns"
    private static let enoughAtPaizoCon =
        "Intro: Enough is Enough - [PaizoCon Online 2025] PFS(2ed) Intro: Enough is Enough"

    @Test(arguments: [
        ("#6-04: An Enkindled Carnival", "6-04"),
        (kingInThorns, "2-00"),
        ("Pathfinder Bounty #14: The Blackwood Truce", "Bounty 14"),
        ("Pathfinder Quest (Series 2) #14: The Swordlord’s Challenge", "Quest (Series 2) #14"),
        ("Quest #1: The Sandstone Secret", "Quest #1"),
        ("Quest #1: The Sandstone Secret - [Con #7] PFS(2ed) Quest #1: The Sandstone Secret", "Quest #1"),
        ("Intro: Year of Immortal Influence", ""),
        ("Intro #2: United in Purpose", ""),
        ("Starfinder Free RPG Day: Battle for Nova Rush", ""),
        (enoughAtPaizoCon, ""),
        ("Quest for the Frozen Flame - [Con #7] PFS(2ed) Quest for the Frozen Flame", ""),
        ("Pathfinder Society Scenario", "")
    ])
    func asksOnlyForAnAdventuresNumber(title: String, text: String) {
        let adventure = SessionFactory.session(title: title, summary: "").adventureEntry
        #expect(CoverFinder.searchText(for: adventure) == text)
    }

    /// For a chronicle sheet added ahead of its report, which knows only its adventure's number (R1.14).
    @Test func findsThePublishedAdventureWithANumber() async throws {
        let search = StubSearch(Covers.catalog)
        let finder = CoverFinder(search: search, table: Covers.table)
        let found = try await finder.adventure(code: "6-04", in: .pathfinder2)
        #expect(found?.title == "#6-04: An Enkindled Carnival")
        #expect(found?.coverArt == Covers.carnival)
        #expect(try await finder.adventure(code: "9-99", in: .pathfinder2) == nil)
        #expect(try await finder.adventure(code: "Special", in: .pathfinder2) == nil)
        #expect(search.questions == ["6-04", "9-99"])
    }

    @Test func anAdventureWithoutANumberGetsItsCoverFromTheTableAndAsksNobody() async throws {
        let search = StubSearch(Covers.catalog)
        let finder = CoverFinder(search: search, table: Covers.table)
        let played = SessionFactory.session(title: Self.enoughAtPaizoCon, summary: "").adventureEntry
        #expect(try await finder.cover(of: played) == Covers.enough)
        #expect(search.questions.isEmpty)
    }

    @Test func aNumberedAdventureIsAskedForEvenWhenTheTableHasItsName() async throws {
        let search = StubSearch(Covers.catalog)
        let table = CoverTable(rows: [Covers.row("PFS2 6-04: An Enkindled Carnival", cover: Covers.enough)])
        let finder = CoverFinder(search: search, table: table)
        #expect(try await finder.cover(of: SessionFactory.session().adventureEntry) == Covers.carnival)
        #expect(search.questions == ["6-04"])
    }

    @Test func findsTheCoverOfTheSameAdventure() async throws {
        let search = StubSearch(Covers.catalog)
        let cover = try await CoverFinder(search: search).cover(of: SessionFactory.session().adventureEntry)
        #expect(cover == Covers.carnival)
        #expect(search.questions == ["6-04"])
    }

    @Test func findsNothingForAnAdventureTheCatalogLacksOrHasNoCoverFor() async throws {
        let finder = CoverFinder(search: StubSearch(Covers.catalog))
        let unlisted = SessionFactory.session(title: "#9-99: Unlisted").adventureEntry
        let coverless = SessionFactory.session(title: "#6-05: Another").adventureEntry
        #expect(try await finder.cover(of: unlisted) == nil)
        #expect(try await finder.cover(of: coverless) == nil)
    }

    @Test func asksNothingForATitleWithNoName() async throws {
        let search = StubSearch(Covers.catalog)
        let nameless = SessionFactory.session(title: "Pathfinder Society Scenario", summary: "").adventureEntry
        #expect(try await CoverFinder(search: search).cover(of: nameless) == nil)
        #expect(search.questions.isEmpty)
    }

    @Test func aSessionsCatalogEntryCarriesItsSavedCover() throws {
        let session = SessionFactory.session()
        let cover = try #require(Covers.carnival)
        let catalog = AdventureCatalog(sessions: [session], covers: [session.adventureEntry.id: cover])
        #expect(catalog.entries.map(\.coverArt) == [cover])
        #expect(AdventureCatalog(sessions: [session]).entries.map(\.coverArt) == [nil])
    }
}

struct CoverTableTests {
    private static let lowerDungeon =
        "Pathfinder Beginner Box (Remastered Edition) - Pathfinder Beginner Box: Menace Under Otari - Lower Dungeon"

    @Test func theSameNameFindsTheCoverHoweverItIsSpelled() {
        let played = Covers.played("Intro to the Year of Battle’s Spark—Enough is Enough")
        #expect(Covers.table.cover(of: played) == Covers.enough)
    }

    @Test func aPartOfTheNameFindsTheCoverOfAnAdventureNamedDifferently() {
        #expect(Covers.table.cover(of: Covers.played(Self.lowerDungeon)) == Covers.upperLevel)
    }

    @Test func aVolumeOfAnAdventurePathGetsItsOwnCover() {
        let second = "Pathfinder Adventure Path #2: The Skinsaw Murders (Rise of the Runelords 2 of 6)"
        let unlisted = "Pathfinder Adventure Path #7: Something Else (Rise of the Runelords 7 of 6)"
        #expect(Covers.table.cover(of: Covers.played(second, in: .pathfinder1)) == Covers.skinsawMurders)
        #expect(Covers.table.cover(of: Covers.played(unlisted, in: .pathfinder1)) == Covers.burntOfferings)
    }

    @Test func anotherCampaignsOrAnUnlikeAdventureHasNoCover() {
        #expect(Covers.table.cover(of: Covers.played(Self.lowerDungeon, in: .starfinder1)) == nil)
        #expect(Covers.table.cover(of: Covers.played("Pathfinder Adventure: Shadows at Sundown")) == nil)
        #expect(Covers.table.cover(of: Covers.played("Pathfinder Society Scenario")) == nil)
        #expect(CoverTable.empty.cover(of: Covers.played(Self.lowerDungeon)) == nil)
    }

    /// The titles of real sessions that have no number, which the shipped table has to know.
    @Test(arguments: [
        ("Intro #2: United in Purpose", Campaign.pathfinder2),
        ("Intro: Year of Boundless Wonder", .pathfinder2),
        ("Intro: Year of Immortal Influence", .pathfinder2),
        ("Intro to the Year of Battle’s Spark—Enough is Enough", .pathfinder2),
        (lowerDungeon, .pathfinder2),
        ("Starfinder Free RPG Day: Battle for Nova Rush", .starfinder2)
    ])
    func theShippedTableHasTheCoversOfUnnumberedSessions(title: String, campaign: Campaign) {
        #expect(!CoverTable.bundled.isEmpty)
        #expect(CoverTable.bundled.cover(of: Covers.played(title, in: campaign)) != nil)
    }
}

struct CoverHostTests {
    @Test(arguments: [
        "https://paizo.com/image/product/catalog/PZO/PZO9001_500.jpeg",
        "https://cdn.paizo.com/image/product/catalog/PZO/PZO9555.jpeg",
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/images/stencil/1280x1280/products/4207/512/PZO2106.png?c=1",
        "https://paizo-images.s3-us-west-2.amazonaws.com/image/product/catalog/PZO/PZO9001.jpeg",
        "https://paizo-images.s3.us-west-2.amazonaws.com/image/product/catalog/PZO/PZO9001.jpeg",
        "https://paizo.s3.us-west-2.amazonaws.com/image/product/catalog/PZO/PZO9001.jpeg",
        "https://PAIZO.s3-us-west-2.amazonaws.com/image/product/catalog/PZO/PZO9001.jpeg",
        "https://s3-us-west-2.amazonaws.com/paizo-images/image/product/catalog/PZO/PZO9001.jpeg"
    ])
    func paizosServersAreAllowed(address: String) throws {
        #expect(CoverHost.isAllowed(try #require(URL(string: address))))
    }

    @Test(arguments: [
        "https://i.imgur.com/nAja3gF.png",
        "https://help.pathfinderinfinite.com/hc/cover.png",
        "https://paizo.com.example.net/cover.png",
        "http://paizo.com/image/cover.jpeg",
        "http://paizo-images.s3-us-west-2.amazonaws.com/image/cover.jpeg",
        // Warhorn keeps no covers of its own.
        "https://warhorn.imgix.net/hbakh3737epwwit5x6khbbxudris",
        "https://warhorn-production-storage.s3.amazonaws.com/covers/6-04.jpg",
        // Another bucket, or a look-alike host.
        "https://paizo-images.s3-us-west-2.amazonaws.com.example.net/cover.png",
        "https://xpaizo.s3.us-west-2.amazonaws.com/cover.png",
        "https://paizo-images.s3.us-east-1.amazonaws.com/cover.png",
        "https://s3-us-west-2.amazonaws.com/another-bucket/cover.png",
        "https://s3-us-west-2.amazonaws.com/paizo-images-copy/cover.png",
        "https://cdn11.bigcommerce.com/s-anotherstore/images/cover.png",
        // A shared host's path that leaves Paizo's folder.
        "https://s3-us-west-2.amazonaws.com/paizo-images/../another-bucket/cover.png",
        "https://s3-us-west-2.amazonaws.com/paizo-images/%2e%2e/another-bucket/cover.png",
        "https://s3-us-west-2.amazonaws.com/paizo-images/%2E./another-bucket/cover.png",
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/../s-anotherstore/cover.png",
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/./cover.png",
        // An encoded slash or a backslash, which would hide the ".." inside one segment.
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/..%2fs-other/a.jpg",
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/%2e%2e%2Fs-other/a.jpg",
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/..%5Cs-other/a.jpg",
        // A path that doesn't decode (%FF isn't UTF-8) is refused, never read raw with its ..%2f hidden.
        "https://cdn11.bigcommerce.com/s-e0sdfpgiwh/..%2fs-other/%FF.jpg"
    ])
    func anyOtherServerIsLeftOut(address: String) throws {
        #expect(!CoverHost.isAllowed(try #require(URL(string: address))))
    }

    /// URL(string:) refuses such an address today, so the folder check is asked directly.
    @Test func aPathThatDoesntDecodeIsLeftOut() {
        #expect(!CoverHost.isInFolder("s-e0sdfpgiwh", path: "/s-e0sdfpgiwh/%2e%2e%2f%zz/a.jpg"))
        #expect(CoverHost.isInFolder("s-e0sdfpgiwh", path: "/s-e0sdfpgiwh/images/a.jpg"))
    }

    @Test func theTableLeavesOutACoverKeptElsewhere() throws {
        let elsewhere = try #require(URL(string: "https://i.imgur.com/nAja3gF.png"))
        let table = CoverTable(rows: [Covers.row("PF2 Adventure: March of the Dead", cover: elsewhere)])
        #expect(table.isEmpty)
    }
}
