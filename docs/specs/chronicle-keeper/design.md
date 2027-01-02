# Chronicle Keeper design

SwiftPM package for macOS 15 and iOS 18: `ChronicleKeeperKit` (what a record means, no UI),
`ChronicleKeeperAccount` (where it comes from and is kept, no UI), `ChronicleKeeperUI` (SwiftUI),
`ChronicleKeeperLedgerUI` (the gold and purchases ledger, R5, with its item icons), `ChronicleKeeperSkinUI` (the
app's own ink and collapsible sections, which both UI targets use), `ChronicleKeeper` (the Mac executable);
`ios/ChronicleKeeper.xcodeproj` hosts the iPhone and iPad app. Each package stays under 5,000 code lines (Stephen,
2026-12-22), so a feature area with one narrow entry gets a target of its own: `ChronicleKeeperUI` makes
`WealthSection(record:store:sheetNote:)` and hands in the chronicle sheet's note, so the ledger never imports it.
What the targets share is `package`, never `public`.
Dependencies: SwiftSoup, ZIPFoundation and tabletop-kit. How the packages and subsystems fit together is in
[ARCHITECTURE.md](../../../ARCHITECTURE.md).

## The site

paizo.com is an old WebObjects site.

- **Sign-in** posts the form (hidden fields, email `e`, password `zzz`) to its session-bound action as an Ajax
  submit (`/wo/` becomes `/ajax/`, with `?_u=SignInPageAjaxSignIn&<ms>`). A wrong password answers HTTP 200 with the
  form again and an `alert-message` box.
- **Summary tab**: two table rows per character. Used for the character list, campaign codes and Paizo's totals.
- **Sessions tab**: 13-cell rows `Date | GM | Scenario | Points | EventCode | EventName | Session# | Player# |
  Character | Faction | Rep | Notes | Edit`, 50 per page, newest first; the "next >" link is session-bound and is
  taken from the page just loaded. Player rows carry the character number; GM-credit rows carry only the player
  number, and "GM <n>" in Rep. Every 13-cell row is a session, whatever its Points cell says: the cell is empty on
  some rows (a first-edition player's, and some second-edition ones), which then read as no points, so the session
  is matched by its character number alone (chronicle-keeper#40). The natural key is event code + session number +
  character.
- **Boons tab**: a plain table after "Boons you have purchased:"; each row has a `downloadBoonPDF` link taking
  opaque character and reward IDs. A response that doesn't start with `%PDF` means not available yet.
  Above it, one block per point type: a character `select` and a link "Rewards purchaseable with <point type>
  (click to expand)". The link is an Ajax update like the Sessions pager's (`onclick="AUL.update('_2', {}, …)"`,
  its `href` the component URL), and answers with a table `Name | Description | Price | Point Type | Character`,
  one reward per row with a Purchase button in the last cell, whether or not a character is chosen. Only the four
  free lists are read (R1.9): `Chronicle Boons - PFS(2ed)`, `Game Rewards - PFS(2ed)`, `Chronicle Boons - SFS` and
  `Game Rewards - SFS`. The selects and every Purchase button share one form, which the app never submits (R9.1).
- **ID card** (R1.17): the Summary tab has a link `wa/downloadOrgPlayCard?file=OrgPlayIDCard.pdf` whose text is
  "Download Your <title> Card". A plain GET with the session answers with a Letter page (made by iText) with the
  card in its top left corner: a 270 × 162 pt bleed box at (54, 622) holding a 3.5 × 2 inch card at (63, 631, 252,
  144). `OrganizedPlayCardTrimmer` doesn't rely on those numbers: it draws the page in gray at 2 pixels a point,
  takes the box around every pixel darker than 245, and makes it as tall as a 3.5:2 card from its top edge, since
  the card's bottom is white. The PDF keeps its text and pictures; only its media and crop boxes change. The trimmed
  card is `card.pdf` beside `account.json`, on this device only: every device reads its own on its next refresh.

## Kit

- `Networking/`: `HTTPClient` and `URLSessionHTTPClient` (sets the user agent, R9.4; the adventure finder's cover
  pictures load through a `URLSession` of their own in `AdventureFinderRows`, with the same user agent),
  `PacedHTTPClient` in front of it for paizo.com (R9.7: the kit's `PaizoQueue` lets one request through at a time,
  in order, half a second after the last answer, and never sends one that was canceled before its turn), `OrganizedPlayClient` (actor: sign-in, paging with a total check,
  PDFs; each step runs through the kit's `PaizoRetries`, R9.8, which the app sets to `.standard` and tests leave at `.none`; `PaizoRetries.isPassing` in `PassingFailure.swift` says which failures pass), `FailureMessage` and `SignInReply` (R1.6).
  - The kept password goes out only through the kit's `KeptPassword` (R9.9). `AccountSession.LiveAccount` makes the
    one the whole app shares, from the Keychain's store that `ChronicleKeeperApp` hands it, and gives it to the
    client; nothing else keeps the store, and a SwiftLint rule (`one_keychain_store`) keeps it that way. The client
    signs in inside `KeptPassword.signIn(with:)`: it submits the form, reads the page that asked for the sign-in,
    and says how paizo.com answered. The sign-in page is opened before, so its failure doesn't count as a
    password sent. The window's and the menu's Refresh go through `AccountSession.refreshAsAsked()`.
  - `RefreshProgress` (R1.18) is the client's `RequestTally`: the client says how many requests are coming as it
    learns of them (three for the Summary, the first Sessions page and the Boons tab; the rest of the pages from
    the first page's "1 to 50 of 77"; three for a sign-in; one for the card) and counts each answer,
    whatever its status, except boon PDFs (`counted: false`). The store resets it at the start of each refresh,
    and the status bar draws it.
  - Boon PDFs download in `boonFetch`, a task the refresh starts and doesn't wait for (R1.7), with
    `BoonDownloadCount` for the status bar. It checks the `signOuts` counter before saving each one, and signing out
    cancels it.
- `Parsing/`: parsers for the sign-in page, Summary, Sessions (`SessionRowParser`, `PointsParser`), Boons;
  `AdventureClassifier` (kind, level range, code).
- `Rules/CampaignRules`: XP and reputation per kind and edition, XP per level (second edition 12, first edition 3),
  starting levels, factions, the SFS2 slow-track date. Values come from the Guide to Organized Play on
  lorespire.paizo.com and are noted next to the code.
- `Rules/ReputationLadder`: the statuses a faction's reputation passes through and where each begins (R2.10), from
  the Guides' "Factions and Reputation" (pfs2guide) and "Reputation Tiers" (sfsguide) pages. `CampaignRules` hands
  out the campaign's ladder, which is empty where the campaign has none.
- `Rewards/`: what a character may claim (R3.9). `RewardRequirementParser` turns a reward's name and description
  into a `RewardRequirement` (adventures played, reputation, sessions, or unknown); `RewardEligibility` checks it
  against a character's sessions, reputation and boons and returns `ClaimableReward`s. Both are pure. The wordings
  they know are the ones in the lists of 26 November 2026, kept as a test fixture whose census test fails when a
  reading changes. `RewardCatalog` (the lists and when they were read) is saved beside the account, in
  `rewards.json`, and survives signing out, as it holds nothing of the account.
- `Progress/`: `ProgressCalculator` (track inference, XP, level), `CreditApplier` (the held-Chronicle queue,
  batch-flush and cap from R2.6-R2.8: sessions played below their adventure's own range are queued, in the order
  played, and applied as a batch once the character's level reaches it, each capped at that adventure's own
  highest level), `CharacterSettings` (the user's own data). `DuplicateCredits` (R2.12) marks, in date order (dated
  sessions first) before `CreditApplier` runs, each later session of an adventure the character already has,
  matched by `AdventureEntry.isSameAdventure` (`SessionProgress.duplicate`, naming the first); `CreditApplier` then counts a duplicate's XP as lost, so totals and levels leave it out with no
  special case. `WealthLedger` gives its group a `.notCounted` gold line (amount 0), `AccessLinkOptions` leaves its
  sheet out and `AccessLinkIndex.isCounted` tells a purchase that its link no longer covers it (R5.12).
  A Replay (`CharacterWealth.replays`, by session key) makes
  `DuplicateCredits` set `isReplayed`, and `SessionProgress.counts` then holds; `LedgerGroup.isLocked` is the one
  place the ledger asks. `DuplicateText` holds the words.
- `Roster/`: `CharacterRoster`, `CharacterMatcher`, `UnreportedSessions` (the sessions made from chronicle sheets
  added ahead of their report, R1.14; see "Sheets added ahead of their report") and `EventDates` (R2.9), which the
  roster builds from every reported session and hands to each character's `ProgressCalculator`. The date a session
  counts as played on is `SessionProgress.date`, a `SessionDate` that says whether it was inferred;
  `PlayedSession.date` stays what paizo.com said, so nothing saved or synced passes a guess off as the site's.
- `Wealth/`: the ledger (R5). Amounts are `Int` copper pieces (`Money`; a credit is 10). Sums aren't
  checked, so typing, a sheet and a file take no amount above `Money.largestAmount`; one that is stored is read as it
  is. `CharacterWealth` holds the
  starting funds override, the gold entered per session key and the purchases by ID; a `Purchase` places itself and its
  sale with `boughtAfter` and `soldAfter`, both session keys (empty for starting gold). `RewardTables` extends
  `CampaignRules` with starting funds and the placeholder amount; `WealthLedger` turns a `CharacterRecord` into lines
  with a running balance; `PurchaseLegality` marks level and rarity. Sources: the Guide's Character Creation, Purchasing
  Guidelines and Selling Gear sections, and its Treasure Bundles table ("10 TB" column); for Starfinder, the sfs2guide's
  Credits Awarded table. `Money.format` always gives gold pieces ("0.05 gp", "11.2 gp") or credits, as chronicles do;
  `parse` still takes "5 cp" or "2 sp". `Money.parse` follows the device's locale, as `format` does: its decimal mark
  ("11,5" is 11.5 gp in Norwegian) and its thousands separator, which counts only before exactly three digits; any other
  comma between digits is refused rather than guessed at, so a typo never multiplies an amount.
- Item prices: `make items` (`scripts/import-items.sh`) runs the `ItemPrices` tool (`ItemPriceImport` target) on the
  pf2e release pinned in `pf2e.release`. It reads both games' `equipment` packs (not `virtual-items` or
  `bestiary-items`; weapons, armor, shields, gear, consumables, backpacks and kits that have a coin or credit price)
  and writes `Resources/Items/items.json` and the ORC and OGL notices, which git ignores. `scripts/check-notices.sh`
  then stops the import when a notice or the kit's source catalog is too large. App and archive builds
  run it; a `CHANNEL=appstore` build fails without it. `ItemPriceList.bundled` loads it through `Bundle.module`.
  The notices come from tabletop-kit's `SourceAttribution` (R9.6): the import tallies each item's `source`, and
  `NoticeWriter` writes the ORC notice and the OGL's Section 15 naming every one of those books from the kit's source
  catalog; `scripts/test-notices.sh` checks that after the import, in CI and in the store build. pf2e's own notice
  files aren't copied: they name about half the Pathfinder books and no Starfinder book.
  A source the catalog can't attribute stops the import with the list, to be added to the catalog in tabletop-kit.
  A test checks the bundled items against the bundled notices; it runs only where `make items` has run, as the
  repository holds neither.
- `Sheets/`: reading a chronicle sheet (R1.10); see "Reading a chronicle sheet".
- `Catalog/`: `AdventureCatalog`, `AdventureFinder`, and the search of the published adventures:
  `AdventureSearching`, `WarhornSearch`, `CoverFinder` (see "Published adventures").
- `Parsing/AdventureLevels`: the one place that says which levels an adventure is for (R2.6): the description's
  (`DescribedLevels`), else `LevelTable`'s. Everything reads `SessionProgress.levels`, which the calculator sets from the
  table it was given, and `hasWarhornsLevels`, whether they are only Warhorn's word. An `AdventureEntry` made from a
  session has what the description or the shipped table says, which tells `CoverFinder` whether to ask for levels;
  `AdventureCatalog(roster:)` gives it the session's own.
- The package `PublishedAdventures`, below ChronicleKeeperKit: the table the app ships with
  (`Resources/adventures.json`, one row per adventure with its levels and, without a number, its cover), read by
  `LevelTable` and `CoverTable`, and how adventures are numbered and named (`AdventureCode`, `AdventureTitle`). It uses
  only the kit's types, so that it can move there when a second app wants the levels.
- The package `LevelNotice`, above ChronicleKeeperKit: the one-time notice about sessions that count differently since
  the app ships with levels (R2.14). `LevelNotice` compares two whole rosters, one made with `LevelTable.empty`, and
  reads only what each reckoning wrote on its sessions (`SessionProgress.levels`, `waitsForLevel`, `xpLost`,
  `pregenLevel`). `LevelNoticeKeeper` decides when; the
  mark is in the device's defaults and doesn't sync. The sheet is `LevelNoticeSheet` in ChronicleKeeperUI. The package
  can go once every player has had it.
- `Storage/`, `Store/`: `CharacterRepository` keeps site data apart from the user's data, keyed by character number
  and a stable session key, so a refresh keeps edits. `CharacterStore` is the `@Observable` model;
  `AccountSession` is signed out, signed in or demo. It is the kit's `AccountProvider` (TablesideAccounts), so the
  kit's `AccountSection` and `AccountSignInForm` show it; the window presents the form from a plain Bool, never
  from the signed-in state. The package `ChronicleKeeperDemo`, above ChronicleKeeperKit, holds the fictional account and
  starts it (`AccountSession.startDemo`).
- `Sync/`: `SettingsMerge` (three-way, per field, overrides per session key), `SettingsSyncCore` with
  `SyncDecisions` (what a batch of records or refused saves asks for, all of it tested), and the
  `CKSyncEngine` glue in `SettingsSync`. What it sends goes through a `SyncQueue`, which is the engine or a test's
  stand-in; what the engine does with it is untested. The container is `iCloud.io.github.scooper4711.ChronicleKeeper`.
  Boon and chronicle PDFs sync through iCloud Documents in the same container (`BoonLibrary`, `ChronicleLibrary`).
  Both stay off in a build without the entitlements; see "Turning iCloud on".

## Turning iCloud on

`CKContainer(identifier:)` stops the app when the entitlement is missing, and macOS stops an app at launch that
claims iCloud without a provisioning profile allowing it. So `SettingsSync` starts only when the Info.plist has
`ChronicleKeeperContainer`, and builds write that key only together with the entitlements. The PDFs need no key:
`FileManager.url(forUbiquityContainerIdentifier: nil)` is nil without the entitlements, and the libraries then use
the local folder.

- iPhone and iPad: `ios/ChronicleKeeper.entitlements` (CloudKit and CloudDocuments, the container as both iCloud
  and ubiquity container, `aps-environment`) and `ios/Info.plist`, which Xcode merges into the Info.plist it
  generates, for `ChronicleKeeperContainer`, the `remote-notification` background mode and
  `NSUbiquitousContainers`, which shows the PDFs in iCloud Drive and the Files app. Both name the container
  as `$(ICLOUD_CONTAINER)`, and the app target takes the two files from `APP_ENTITLEMENTS` and `APP_INFOPLIST`, all
  set in `ios/Signing.xcconfig`: a contributor's `Local.xcconfig` names their own team's container, or empties the
  two files for a team without iCloud. `make simulator` builds unsigned, so it leaves `ios/Info.plist` out.
- Mac: `Resources/ChronicleKeeper.entitlements` holds only the sandbox. `scripts/build-app.sh` calls
  `scripts/add-icloud-entitlements.sh` when it signs for the team and has a Developer ID provisioning profile with
  iCloud (`PROVISIONING_PROFILE`; the release workflow decodes it from the `DEVELOPER_ID_PROVISIONING_PROFILE`
  secret). That runs tabletop-kit's script of the same name for the CloudKit and push entitlements
  (`com.apple.developer.aps-environment` on the Mac), the two identifiers and the embedded profile, then adds
  CloudDocuments, the ubiquity container, `ChronicleKeeperContainer` and `NSUbiquitousContainers`. Without a
  profile, and in every ad hoc build, the app keeps its data on the Mac.

CloudKit keeps a Development and a Production database per container, and they don't see each other. Builds
installed from Xcode use Development; TestFlight and App Store builds use Production. The Mac build uses Production
unless `ICLOUD_ENVIRONMENT=Development`, which is how to sync it with a device installed from Xcode. Before a
release, deploy the schema to Production in the CloudKit Console.

## The ledger's storage

An older build decodes `CharacterSettings`, drops fields it doesn't know and writes the rest back, so the ledger
lives outside the `settings` JSON. In memory it is `CharacterSettings.wealth`, left out of its `CodingKeys`, so the
store, its updates and merging need nothing new. On disk `FileCharacterRepository` keeps it in `wealth.json`
beside `settings.json` and joins the two when loading. In CloudKit it is the `wealth` field (BYTES) of the
`Character` record: an old build sets only `settings` and `portrait`, so the server keeps `wealth`. The sync
ledger stores the agreed wealth beside the agreed settings (`SyncLedger.Entry.ancestorWealth`). `WealthMerge`
merges entered gold and purchases per key, three ways, as overrides are; the starting funds pick as a field.
Earned income (R5.14) is one more such map, `earnedIncome`, left out of the JSON while empty and moved with a
session's gold (`SheetTransfer`). An older version on another device carries it along whole and never changes it,
but doesn't move it when it moves a session's data, so income can stay under the old key until that device updates.
The pregen marks (`pregenLevels`) and the choice to apply a credit at once or hold it (`creditTimings`, R2.13)
are such maps too. `creditTimings` holds each `CreditTiming` as its raw text, so a value a later version adds is
kept, and read as no choice. `chronicleNumbers` holds only the numbers the player typed (R2.15): a counted one would
be wrong as soon as an older session is reported late. Versions since 1.2.0 keep it as an unknown field. 1.4.0 keeps the whole field as an unknown one: its choices survive a rewrite there and
a merge after it. What released versions saved (the settings, the
ledger, the account, the sync state and the iCloud record's JSON) is in `Tests/SavedFormats/<version>/`, each file
written by that version's own code, and `SavedFormatTests` reads each with today's code. It also checks that today's
code still writes the newest folder. A released version's file is never written again. `1.5.0-649` is what build 649
wrote, which the public beta's testers have.

1.5.0 and older don't know `chronicleNumbers`. They keep it, but when such a device gives a waiting sheet to its
session, the number stays under the sheet's old key, where nothing shows it. `placeLeftNumbers` takes it along, each
time the app looks for sheets: the reading's `pendingFile` names the character and the sheet it waited as, so nothing is
guessed. Without exactly one such reading the number stays where it is, and a number the session has already wins.
Everything else a session has moves in 1.5.0 as well.

The same risk lives inside the ledger: a later version may add fields to a purchase (crafting). So
`CharacterWealth`, `Purchase` and `AccessLink` keep any field they don't know (`UnknownFields`) and write it back
as it was, and an older version moving or selling a purchase keeps what a newer one added.

A purchase's link to the boon or Chronicle Sheet that makes it legal (R5.10) is such a field: `Purchase.accessLink`,
an `AccessLink` holding the kind, the source's ID and, copied in so the row reads the same offline, the source's
name and its character's. The kind is a string, not an enum: one a newer version adds (a third thing to link
to) is kept as read, shown by the copied names and treated as shareable, where an enum would make the ledger
unreadable and hold the whole character back from syncing. A boon's ID is `Boon.id` (paizo.com's own character and reward keys, the same across
refreshes); a Chronicle Sheet's is the character number and the session's `keyWithinCharacter`, as a character can
be renamed. It rides in `wealth`, so it syncs with no change to the CloudKit schema, and a build from before it
keeps it. Nothing stores the other direction: `AccessLinkIndex` reads every character's purchases and answers
where a boon or sheet is used, for the picker, the Boons section and the rule that a boon covers one purchase.
`CharacterStore.link` enforces that rule by unlinking the boon's other purchases first, on whichever character.
Merging can't: purchases merge one at a time (`WealthMerge`), so two devices that each linked a boon leave it on two
purchases, and `AccessLinkIndex.conflictNote` says so under both.

Data this build can't read is never written over. When `settings.json` or `wealth.json` won't decode,
`CharacterStore` keeps nothing it read, says so, and refuses to save or merge settings until it can read them:
saving what little was read would overwrite both files, and syncing would spread the loss. A `Character` record on
the server whose ledger won't decode (saved by a newer version) is held back (`SettingsSyncCore.merge`): this device stops
sending that character, so its copy doesn't overwrite the newer one, and the user is told to update.

What was last synced (`sync-state.json`, `SyncLedgerFile`) follows the same rule (#232). `CKSyncEngine`'s state in it
is Apple's: when only that doesn't decode, the agreed copies stay and the engine fetches everything again. Such an
engine may report the account as a sign-in, which then keeps the agreed copies too (`SettingsSyncCore.signedIn`).
When the bytes of this file or of the user's settings can't be read, syncing doesn't start, and `retrySync` tries
again when the app comes to the front. A file that doesn't decode is set aside as `sync-state-unreadable.json`.
Known limits: this device then merges as a new one does, so its values win where iCloud's differ, and the user is
told. And when the engine's state is lost and the iCloud account was switched while the app was closed, the agreed
copies of the old account stay, since the engine's sign-in looks the same as for the account that was there all along.

While the user's deletion of the app's iCloud data pauses syncing (#300), the file also holds `pause`; otherwise it is
as 1.5.0 writes it. A fetched deletion with the reason `.purged` sets it, and so does a save answered
`.userDeletedZone`. `SettingsSyncCore.allowed` is the one gate for what goes up, and lets nothing through while it is
set. It ends with `resume`: the user's button, or a switch to another iCloud account. Signing out and in keeps it, as
the file names no account. A save answered `.zoneNotFound` makes the zone again, as in the kit's `LibrarySync`. A file
that doesn't decode at all loses the pause. The pause is `unsaid` until the user closes the alert about it, so one the
system dropped comes at the next launch.

An item the item data sells in batches (candles, 1 cp for 10) is bought by the batch: the purchase is named
"Candle (10)" (`PricedItem.purchaseName`), its price is the batch's, and its quantity counts batches.

## Files for a backup and an import

A backup is a .zip archive of CSV files, so that a player can read it without the app (#310). An import takes the same
files, made by hand or copied from a spreadsheet. `RecordFiles` writes and reads them, and `ZipFiles` opens and makes
the archive. Nothing in the app uses them yet.

| File | One line for each | Columns a file made by hand needs |
| --- | --- | --- |
| `characters.csv` | character | Character |
| `sessions.csv` | session | Character, and Date or Scenario |
| `purchases.csv` | purchase | Character, Item |
| `sheets.csv` | chronicle sheet that was read | only the app writes it |
| `backup.csv` | backup: format, version, time and how much is in it | only the app writes it |

- **Columns are found by heading**, in any order, whatever the case and the spaces. An unknown one is named and left
  out. A missing column never changes anything, and is told apart from an empty cell.
- **Commas, semicolons and tabs** all separate; the first line that says something shows which. The app writes UTF-8
  with its mark, without which Excel misreads names.
- **What could mean two things is never guessed.** "2/4/2026" and "1,234" are settled by the other cells of the file,
  or asked about once. What can't be read keeps its text for the preview.
- **Any text that a spreadsheet would run as a formula** gets an apostrophe in front, which comes off again. That holds
  for the IDs too, as they can come from a file somebody else made. Numbers get one as well when they start with a
  minus, and reading doesn't take it off a number: no column has a number below zero, so its line waits.
- **A number the app's own fields wouldn't take** can't be read: a quantity outside 1 to 999, a level above 30, XP
  above 999, and an amount of money below zero or above 100,000,000 gold pieces or credits. A sheet's levels are 1
  to 30. An amount with a fraction of a hundredth, such as "0.001", isn't rounded: it can't be read either.
- **Chronicle From** says how the app came by a Chronicle's number: typed, sheet or counted. A counted one is never
  read as a known one. An unknown word is named, and its number isn't taken.
- **XP and Track** hold only what the player corrected. Written out for every session, a restore would turn each worked
  out value into a correction.
- **Bought After and Sold After** are for people: a scenario, a Chronicle's number, a date or "start". The app writes
  the scenario, or the date where the scenario's number would mean an earlier play, and never a counted number. Beside
  them, Bought After ID and Sold After ID name the exact session for a restore.
- **Levels** are written "1 to 4", since a spreadsheet makes a date of "1-4".
- **The format's number** goes up only when an older version would read a file wrongly. A file with a higher number than
  the app knows is refused.

**A restore never loses something quietly.** A missing column keeps what the app has, and an empty cell empties it. A
purchase or a sheet with a cell that can't be read waits as a whole, so that "Uncomon" doesn't become common.

The files beside the tables lie as in the app's own folders:

| In the archive | What |
| --- | --- |
| `Chronicles/123456-2001/1234#1.pdf` | a chronicle sheet, by character and Session ID |
| `Chronicles/Pending/123456-2001/<id>.pdf` | the sheet of a session that paizo.com doesn't list yet; File in `sheets.csv` |
| `Chronicles/123456-2001/Character Sheet/<name>` | the character's own sheet |
| `Portraits/<name>.png` | Portrait in `characters.csv` |
| `Boons/<character's name>/<boon>.pdf` | a boon |

File and Portrait are read only when they are plain names below their folder (`DocumentFileName.isPlain`), since the
app moves or deletes what they name. `ChronicleLibrary.pendingURL` and `PortraitStore.url(forFileName:)` ask the same
of every stored name.

`Tests/RecordFileSamples` has samples that Chronicle Keeper for Android reads too.

**An archive can come from a stranger.** `ZipReader` takes all of it or nothing. It refuses a path that leads out of its
folder, a link, two paths for one file, and more entries or bytes than its limits. It counts the bytes as they come,
since the stated size is the archive's own word, and compares every checksum. It also compares the number of entries
with the one the archive states: ZIPFoundation ends its list at the first entry it can't read, without an error.

### What an import would change

`RecordImport.preview` is one function: the files' bytes, what the app has, the player's answers and the time give the
preview, and with it the exact values to write. It writes nothing. `CharacterChange.apply` puts the values into a
character's settings, and the preview uses it for its own reckoning too, so the two can't differ. Nothing in the app
uses it yet.

- **How much:** 50 files, 4,000,000 bytes each, 20,000,000 together; above that nothing is read. `ImportLimits` is asked
  with the files' sizes first. A character takes 2,000 lines of a kind, and has at most 2,000 purchases and 2,000
  sessions afterward: far below where sums of money overflow, and with names of an ordinary length about half of what the
  character's record in iCloud has room for. A name or an ID in purchases.csv has at most 500 bytes of UTF-8, or its
  line waits.
- **What a file is, its headings say.** Item makes it purchases, Date or Scenario sessions. Both or none of them is
  asked about. The other three kinds of file belong to a restore, and are named and left alone.
- **A file is known by its bytes** (the first 8 bytes of their SHA-256). The same bytes twice are read once. Answers are
  kept by file and line, so an edited file is asked about anew. What a line adds has the ID `import-<file>-<line>`, with
  seven digits for the line, so that it is the same each time and on every device, and sorts as the lines do. So a file that was
  edited is a new one, whose lines are found again only by what they say: a line whose price was corrected in the
  spreadsheet is a new purchase, and the old one stays.
- **Characters:** the full number, the part after the dash, or a name that only one character has. Another player's
  number is refused. The number that is used is always the app's own, never the file's text.
- **Sessions come first**, whatever the order of the files, so that the purchases find their numbers and sessions. Each
  file is taken in before the next is looked at, so files chosen together give the same as one after the other, and a
  newer copy of a file beside the old one doubles nothing.
  1. The session that this very line made before, then the one its Session ID names, if the character has it.
  2. The character's only play of the adventure, whatever its date. Of several, the nearest day; a tie is asked.
  3. None: a session paizo.com doesn't list yet, as with a chronicle sheet added ahead of its report. It needs the
     adventure's number and a day. Season 0 is how a character was made and never becomes a session.
  - This comes before the matching of chronicle sheets, which leaves out a session that has a sheet.
  - Two lines for one session, or two for one adventure not played yet, are asked about.
- **A value the player has stays**, and an empty one is filled. XP and Track go in only where they differ from what the
  app works out. Two lines with one Chronicle number wait, and so does a number another session has.
- **Purchases:** first the line's own ID: what came from it before is left alone, whatever the player made of it
  since. Then the Purchase ID. Two lines with the ID of one purchase wait, as when a row was copied to add another
  one, and "it's another one" lets a line go on without its ID. Then the same item, price, quantity and place: of k equal lines and m equal purchases, k
  minus m are new. The same item, price and quantity after another adventure is asked about. A purchase that is found
  gets the sale and the access it lacks. Everything else stays as the app has it, and the preview names each value the
  file has differently.
- **Places:** a scenario is its first play, and for a sale the first that isn't before the purchase. A day is the last
  adventure up to it. A repeat without a Replay takes nothing. A Chronicle's number that somebody knows is taken; one
  that the app only counted is confirmed once for each character, with the session it means. When it comes to mean
  another session, it is asked again. A column and its ID that name different sessions wait.
- **Items are found by name** when exactly one has it, whatever the case and the spaces, with straight or curly
  apostrophes, and with the part in parentheses at the end or in front: "Healing Potion (Minor)" is "minor healing
  potion". None or several are never guessed at: the item goes in as the player's own, and then it needs a price. An
  empty price, level or rarity comes from the list. The list has some items by the ten. Without "(10)" in the name, an
  empty price is asked about.

`Tests/RecordFileSamples/import` has cases for both apps: files, answers, the preview and the ledger afterward.

## Reading a chronicle sheet

A sheet is read in three steps (R1.10), all on the device:

1. **Lines.** A `RecognizedLine` is a piece of text and its box, in fractions of the page with `y` from the top.
   `PDFTextLines` takes them from the PDF itself: its text and the values of filled form fields. Sheets made for
   online play (rpgchronicles.net and the like) hold their values as page text, so they are read exactly and at
   once. `SystemTextRecognizer` (the kit's `TextReader`, behind the `TextRecognizer` protocol) reads a picture of the
   page, handwriting included: a scan has no text of its own, as the document scanner hands over pictures.
   `SheetReader` asks the PDF first, and recognition when the PDF's text gives no reward: a scan, or a printed
   sheet filled in by hand. Recognition gets a picture 2,400 pixels wide (`SheetPage`): at 1,600 it missed a lone
   handwritten "4" on a real sheet. `SheetPage` draws the page itself, in sRGB, as PDFKit's thumbnail has the color
   profile of the screen: with some screens a printed "Total XP" or a lone "4" was missed, also once the thumbnail was
   converted (#279). A lone digit can still be missed, and its field then stays empty. Vision can answer in another alphabet's lookalikes ("Total XP" with a Cyrillic
   "ХР"), whatever languages it is told to read, so `LatinLookalikes` puts the Latin letters back (#188).
   `TextReader` asks Vision in another way than the app did before (#240): the older request held one of the threads
   all async work shares, and the new one stops when its task is canceled, which `SheetReader` passes on, as a sheet
   not read to the end isn't one with nothing on it. It gives an extra line or two on every chronicle sheet; why isn't
   known. A line outside a value's box changes nothing, and a second one in the box leaves the value unread (step 3).
   Only a number found in an empty box would be taken for a value, which the user then sees before it counts (R1.11).
   PDFKit's `characterBounds(at:)` doesn't count characters the way
   `PDFPage.string` does, so `PDFTextLines` asks a selection of each word where it is, and joins the words of a
   line that have no wide gap between them: PDFKit's own lines run the width of the page.
2. **Format.** `SheetLabel` knows each box's label in every season's wording; `SheetPrinting` knows the rest of the
   sheet's own printing (the names along the reward column, the signs between its boxes, the "FOR GM ONLY" banner
   right above the event code), which is never taken for writing. `SheetFormat` works out where the reward boxes
   are, as that changed:

   | Sheets | Reward labels | The label is |
   |---|---|---|
   | Pathfinder season 1, the first of season 2, quests 1 to 12, early bounties | XP Gained, GP Gained, Earn Income | under its box |
   | Pathfinder, the rest of season 2 | XP Gained and GP Gained only | over its box |
   | Pathfinder seasons 3 to 7, intros, later quests and bounties | XP Gained, GP Gained | over its box |
   | Pathfinder season 8 | XP Gained (GM ONLY), Gold Gained (GM ONLY) | under its box |
   | Starfinder seasons 1 and 2 | XP Gained (GM ONLY), Credits Gained (GM ONLY) | under its box |

   "Final XP" is printed only where the label is under its box and "Total XP" only where it is over; the sheets
   with neither have no "Starting XP" either, and print the label over. Any other combination settles nothing, and
   no reward is read. In the top and bottom strips (character number, event code) the label is under its box on
   every sheet. The gold box's wording says whether the sheet pays in gold or credits.
3. **Values.** `SheetInterpreter` takes a reward from the box between its label and the next label on the box's
   side, and only when exactly one written line is there and `SheetNumber` reads it as a clean number. The
   character number's two boxes may come as one line, and most Pathfinder sheets print its leading "2"
   themselves. The code comes from the title, at the top of the sheet, through
   `AdventureClassifier.code(inText:)`, the same function that gives a session's code, so the two compare as text.

Every "never guess" rule is a way of returning nil: a `SheetReading` has only optional values, and the rest of the
app treats nil as "no sheet".

The reader is tested against a census of every chronicle, `Fixtures/chronicle-formats.json`: for each of the 241
Pathfinder Society and Starfinder Society (second edition) sheets, its own short printing with positions (titles
and labels, none of its prose) and the box its layout gives each value. `scripts/chronicle-format-census.py`
writes it from a checkout of pfs-chronicle-generator, which holds every blank chronicle and a layout for each.
The tests write a value in each box and a wrong one in every neighboring box, and read the sheet. A layout that
puts a value outside the box the sheet's own labels give it is left out, and the script lists those.

### Checking a reading

`SheetChecker` compares a reading with its session and the ledger and gives a `SheetMismatch` for each
disagreement (R1.12): the character's own part of the number, the adventure's code, the XP and the gold. It is
pure: a character's record and the roster in, warnings out.

- The XP is compared with what paizo.com's record alone gives (no sheet, no override), and only where that is no
  guess: the Guide's XP for the adventure's kind, on a track the reputation or the campaign's rules settle. XP the
  adventure can't give gets its own wording, as it isn't counted (R2.11).
- A mismatch's `id` is its kind and the sheet's value ("character:2002"). Clearing a warning puts the id in the
  reading's `clearedWarnings`, so the sheet read again with another value warns again, and the same value doesn't.
- `CharacterRoster` keeps the `EventDates` it worked out, as the checker needs the day a session counts as played
  to know whether slow track was allowed.

### Keeping a reading

`CharacterStore+Chronicles` attaches, removes and finds the PDFs. `CharacterStore+Sheets` reads a PDF (`read`, through
the store's `SheetReader`, which tests replace), keeps the reading the user confirmed (`keep`), clears a warning and
takes the sheet's gold over typed gold.

- `keep` fills `wealth.earned` for the session when that is empty, or still holds what the earlier reading put
  there: gold a reading filled in is the sheet's, so a corrected reading corrects it. Gold the user typed stays
  (R5.11).
- Removing a sheet removes its reading and leaves the gold and the user's corrections.
- The confirmation (R1.11) works on a `SheetDraft`: the three fields as text. It says which fields hold text that
  isn't a value, and makes the corrected reading. `SheetInterpreter.locatedReading` gives, with the reading, where
  on the page each of the three values was found (`LocatedReading.places`), which the confirmation outlines.
  `SheetPage.turned` turns a PDF's pages for a sheet that came in sideways, and the sheet is then read again.

### The confirmation and the warnings

`SheetConfirmation` is the one screen of R1.11, and every way of adding a sheet ends in it: "Attach PDF…", "Scan
Sheet…", a PDF dropped on a session (`ChronicleDropTarget`, R1.13) and "Read Sheet…" for a sheet that is already
attached. `SessionSheet` is what these views share: the session, its character and the store.

- **The size of a page's picture** comes from `PagePicture` alone, as a PDF can give its page any size. It takes the
  media box, which is also what is drawn. A side under 1 point or over 1,000,000 isn't a page's, and there is no
  picture. A page that would need more than 10,000 pixels a side or 25 million in all gets a smaller one. That is
  about 100 MB of memory at most, and a session's page draws three pages at most. `SheetPage` and
  `OrganizedPlayCardTrimmer` both ask it. A session's page says in words when no page can be drawn (`SheetDrawing`),
  and shows a very narrow one at most 12 times as high as wide, or it would take many screens of scrolling. The
  reading view, which is PDFKit's and shows the crop box, says so when the first page's media or crop box has no such
  size. The file stays as it is, and its values can still be typed in. The system's preview shows such a page empty,
  so the session's page offers Share instead.
- The page is `SheetPageView`, PDFKit's own `PDFView` wrapped for SwiftUI, so zooming is the same on the Mac, the
  iPad and the iPhone. The outlines around the values read are annotations on the copy shown; the PDF that is kept
  is the user's file as it came, turned if they turned it.
- Turning the page reads the sheet again, since a sideways page reads as nothing. Fields the user has typed in
  keep what they typed.
- The fields' warnings come from `SheetChecker.mismatches` on the values as they stand, so correcting a misread
  number takes its warning away before anything is kept.
- The system's document scanner can't carry the fields: its own screens find the sheet's edges and let the user
  crop and retake. So a scan is the scanner, then this screen, which comes up when the scanner has gone. There is
  no other review of the picture.
- Keep saves the PDF, then the reading. A sheet read again is saved only when it was turned.

Uncleared warnings show in three places: the sheet's button in the adventures table becomes the warning's sign,
the session's Chronicle Sheet section lists each in words with Clear Warning (`SheetReadingSummary`), and the
ledger shows the gold warning under the adventure's field with "Use the Sheet's Amount" (`SheetFundsNote`), or
"From the Chronicle Sheet" when the amount is the sheet's. The demo's sheet has a reading that names another
demo character (`DemoChronicles.reading`), so the demo and the UI tests show a warning.

### Sheets added ahead of their report

A sheet whose session paizo.com doesn't list yet (R1.14) is stored as nothing new: its reading goes in the same
`sheetReadings`, under the key `unreported/<id>` (`UnreportedSheet`), and its gold, its correction and the
purchases after it are filed under that key like any session's. The reading also holds what makes the session:
`playedOn`, `addedAt` and, once looked up, the adventure's `title` and `levels`. So it rides in `wealth` and syncs
with no change to the CloudKit schema; a build from before it keeps the key (`UnknownFields`) and shows nothing
for it.

- **The session.** `UnreportedSessions` builds a `PlayedSession` from each such reading, and `CharacterRoster`
  hands it to `ProgressCalculator` with the reported ones, so XP, level, the held-Chronicle rules, the ledger,
  "Who can play...?" and the access links treat it as a session without knowing better.
  `PlayedSession.unreportedID` is all that tells it apart: its `id` and `keyWithinCharacter` are the unreported
  key, and `isReported` is false. `RewardEligibility` counts reported sessions only.
  - The adventure is another session's `AdventureReference` when any character has played the same number
    (paizo.com's own title, levels and product); else the name and levels a catalog gave; else a title made from
    the number (`AdventureClassifier.title(forCode:)`: "#6-04", "Quest #14"), which reads back as the same code
    and kind. Levels from a catalog travel as a description the classifier reads (`LevelRange.summaryText`).
  - The day is kept as text ("2026-11-21", `SheetDay`), so it stays the day the user chose in any time zone, and
    becomes midnight on the United States' west coast, as paizo.com dates a session: a sheet and a session of one
    day sort as one day. The date on a sheet isn't read: 11/12 is two different days to two GMs, and the reader
    never guesses. The day starts as today and the user sets it.
- **The name.** `CharacterStore.nameUnreportedSheets` asks the catalog covers come from
  (`CoverFinder.adventure(code:in:)`) for each sheet known only by its number, after a sheet is kept and after a
  refresh, and keeps the title and levels in the reading and the cover with the account. A failed lookup is asked
  again next time; the demo has no catalog, and its sheet is of an adventure another demo character played.
- **The PDF** waits in `Chronicles/Pending/<character number>/<id>.pdf`
  (`ChronicleLibrary.fileURL` gives that for an unreported session, so attaching, replacing and removing need
  nothing of their own). `namedFiles` looks one folder deep and never sees it.
- **The match.** `PendingSheetMatcher` is pure: every character's sessions in, matches out. A character plays an
  adventure once for credit, so the rule is the same character and the same scenario number, with no test of
  dates; a session that has a sheet (a PDF or a reading) is left alone. Among several sessions of one number
  (data paizo.com shouldn't have, but does), the one with the sheet's event code is preferred, then the oldest,
  and each takes one sheet. `elsewhere` lists the sheets with no session of their own whose number and event code
  are those of a session of another character in the campaign; those are offered, never taken.
- **Adopting.** `CharacterStore.adoptReportedSheets` runs wherever the files are looked for (after loading, after
  a refresh, when the library is known) and when a sheet is kept. For each match `CharacterSettings.adopt` lifts
  out what is filed under the unreported key (`SheetTransfer`: reading, gold, correction) and files it under the
  session, where gold and a correction the session already has stay; `CharacterWealth.movePurchases` re-keys
  `boughtAfter` and `soldAfter`; and `relink` points every character's purchases linked to the sheet at the
  session. Two devices doing this from the same account arrive at the same data.
  - **Data first, file after.** Only the user's data moves in that step, so a device holding just iCloud's
    placeholder of the PDF adopts too and nothing counts twice. The reading remembers where the PDF waited
    (`pendingFile`), and `locatedFiles` moves it to the session's place when it is on this device
    (`ChronicleLibrary.adopt`, which asks iCloud for it otherwise); until then the pending file is the
    session's sheet. The plan first had the adoption wait for the file, which would have shown the adventure
    twice on every device without it.
- **The user's ways out.** `deleteUnreportedSheet` removes the PDF and everything filed under the key except the
  purchases, which the ledger then lists last (R5.8). `attach(_:)` files a sheet under a session the user chose
  (one of `sessionsWithoutSheet`) or under another character's session (`sessionElsewhere`): the same transfer,
  to another character's settings in the second case, where the purchases stay behind. "Keep Waiting" puts the
  match's id among the reading's `clearedWarnings`.
- **Checking.** `SheetChecker` has no record to compare an unreported sheet's XP with, so only XP the adventure
  can't give is reported; the character warning says whom the sheet was added to; and a sheet waiting beside a
  reported session of its number says that paizo.com already lists the adventure.

In the interface the marking is `UnreportedBadge`, `Color.unreported` and the words in `UnreportedText` (kit, so
they are tested): the row's title, status line and badge (`AdventureCells`), the section's title, the note under
the level, the sidebar's badge, the ledger group's title and `UnreportedBanner` in the details. "Add Chronicle…"
(`AddChronicleMenu`) is the row's own `ChronicleMenu` on a session that doesn't exist yet: an unreported session
with a new id and an empty reading, which `SheetConfirmation` then fills, with a scenario number and a day
(`SheetDraft.code`, `SheetDraft.day`). Removing goes through `UnreportedRemoval`, which asks and, for attaching,
shows `AdventureChooser`. `SessionDetailView` goes back to the character when its unreported session is gone.
The demo's second character has such a sheet (`DemoChronicles.unreportedReading`).

## App Store builds

TestFlight and the App Store get two builds under one bundle ID, uploaded from `main`:

- Mac: `make appstore` (`CHANNEL=appstore scripts/build-app.sh`) compiles the same sources with `-DAPP_STORE`, then
  hands the app to tabletop-kit's `scripts/package-appstore.sh` (its `appstore-build` spec), which compiles the icon,
  signs with the Apple Distribution identity and writes `build/appstore/Chronicle Keeper.pkg`.
  `PROVISIONING_PROFILE` is then the Mac App Store profile, which carries iCloud as the Developer ID one does.
  `TRIAL=1` checks the package without certificates; `UPLOAD=1` sends it to App Store Connect.
- iPhone and iPad: `make archive` (`scripts/archive-ios.sh`) writes `build/ChronicleKeeper.xcarchive`, which Xcode's
  Organizer uploads, signing it for distribution.

Both take the version from the `VERSION` file, which names the release being worked toward, and the build number
from the number of commits (`scripts/version.sh`), so the two builds of one commit agree and every merge to `main`
raises the number App Store Connect needs to grow. The `VERSION` and `BUILD_NUMBER` environment variables override
them.

### The Android bundle

Chronicle Keeper for Android takes from this app what git ignores here: the item prices with their licenses, the item
icons, the painted skins' pieces and the rosette beside Fame. `scripts/make-android-bundle.py` packs them, laid out
like this checkout, with a manifest and the skins as data (`ChronicleKeeperSkinsExport`, which reads the catalog the
app itself uses, `AppSkinCatalog`). The icons are WebP, made from the original pictures, because not every Android
device reads HEIC; the packed copy of `item-icons.tsv` names them so. A missing part stops the packing.

`appstore.yml` checks the token for the private bundle repository first, packs after the tests, and publishes after
the upload as the release `bundle-<VERSION>-<build>`, with tabletop-kit's scripts (its `app-store-pipeline` spec, R8
and R9). Every upload publishes one, and the Android app pins the one it uses. Publishing never replaces a finished
bundle. The only release it can delete is one with the tag of the build it is publishing, left unfinished by an
earlier attempt at that same build.

## Published adventures

"Who can play...?" (R3.7) lists the adventures the player's sessions name (`AdventureCatalog`) and adds the
published ones a search finds (`AdventureSearching`). `WarhornSearch` is the search, over the kit's `WarhornCatalog`
(`OrganizedPlay`), which Turnkeeper uses too: it turns the kit's adventures into entries and lists a number once
where Warhorn has it under two titles. It sends through the app's own `HTTPClient` (`CatalogConnection`), so each
request names the app as every other does. The kit's catalog posts a GraphQL query to
`https://warhorn.net/graphql`, which needs no sign-in, for `globalScenarios(query:first:after:)`, whose `query`
matches any part of a scenario's name, a hundred to a page in the order of the names. The app keeps no copy.

Warhorn answers with every game's scenarios and with the entries events made for themselves, so
the kit keeps only those that are not `isCustom` and whose campaign code is PFS1, PFS2, SFS1
or SFS2, and drops the stand-ins ("Scenario Pending", "Infinite Scenario"). The search has no campaign filter, so:

- Text that starts with a number ("6-04", "7-1") is asked for under each campaign's code ("PFS2 6-04"), as
  Warhorn names a scenario "PFS2 6-04: An Enkindled Carnival". That is one small page per campaign.
- Other text is asked for as typed, from three characters on, and read for at most 15 pages; the
  adventures behind a common word come after pages of other games' scenarios. When pages are left unread the
  results say so (`isComplete`) and the finder asks for more of the title. Warhorn allows an address 300 requests
  in five minutes, which bounds this; a refusal (HTTP 429) is reported as such.

The finder waits 350 ms after the last keystroke, and a newer question cancels the search under way. Warhorn's
answer is kept with the question it answers, and merged into the list only while that is the question in the
field: until the new answer comes, the list holds just the player's own matches, never the last question's
published ones. An answer that comes in as its search is canceled is dropped. A failure leaves the player's own
adventures listed, with the reason (`AdventureSearchFailure`). The finder builds its `AdventureCatalog` when it
opens and again after a refresh or a new cover, and works the list out when the question, the answer or the
catalog changes, not on every redraw; each `AdventureEntry` works its name key out once.

The kit spells a name the way the Sessions tab does ("#6-04: An Enkindled Carnival", "Bounty #10:
Hillcross Roundup"), so `AdventureClassifier.code` reads the same code from both. Levels come from `minLevel` and
`maxLevel` (lowest first, should Warhorn have them backwards), Repeatable from the campaign's tags, the cover from `coverArtUrl` (Paizo's own image servers), and
the kind from the title (`AdventureClassifier.kind(ofPublished:)`).

`AdventureEntry.isSameAdventure` decides both "already played" and which entries are one adventure: the same
product, or the same code in the same campaign, or, when either has no code, the same name. Warhorn numbers some
adventures the Sessions tab only names ("#7-01: Intro: Year of Battle's Spark" for "Intro to the Year of Battle's
Spark"), so `AdventureTitle.isSameName` compares the words that name the adventure, and takes one name inside a
longer one for the same when it is at least twelve letters long. `AdventureCatalog.merged` puts the published
entry in place of the sessions' spellings of it.

The demo's search is `DemoAdventureSearch`: a few made-up adventures, some of which its characters have played,
without the network.

### Covers of played adventures

`AccountSnapshot.covers` holds the cover of each adventure in the sessions, by `AdventureEntry.id`, in
`account.json` with the rest of what a refresh reads (R3.8). `CharacterStore.refresh` reads the account, carrying
the covers over, and then starts a cover pass (`CharacterStore.coverPass`), in which `CoverFinder.covers(of:)`
looks up each adventure that has none.

A numbered adventure is one search of the catalog by its number (`CoverFinder.searchText`: "6-04", "Bounty 14",
"Quest (Series 2) #14"), taking the cover of the result that `isSameAdventure`. Warhorn has a cover for every
numbered adventure it lists, so only one newer than its catalog comes back without.

Warhorn keeps no covers: it stores a cover's address as whoever entered it typed it. So the kit's `CoverHost` keeps
only https covers on Paizo's servers, as PRIVACY.md promises: paizo.com and its subdomains; Paizo's image buckets at
Amazon, by exact host (`paizo-images` and `paizo`, in both of Amazon's spellings of `us-west-2`); and, on hosts that
serve many owners, Paizo's own folder: its store's on `cdn11.bigcommerce.com`, and the `paizo-images` bucket in the
path on `s3-us-west-2.amazonaws.com`. On those shared hosts a path with a `.` or `..` segment, plain or
percent-encoded, is refused, since it could lead out of Paizo's folder. The kit's catalog drops any other
cover, `CoverTable` any other row, and the update script applies the same list. In November 2026 that left out
one cover, on imgur.

An adventure without a number is never asked for: paizo.com and Warhorn name these too differently to search
for one by the other ("Pathfinder Beginner Box: Menace Under Otari - Lower Dungeon" is Warhorn's "Menace Under
Otari, Part 2: Lower Level (from PF2 Beginner Box)"), and a title can carry the event the session was played at
("... - [PaizoCon 2024] PFS(2ed) ..."), which `AdventureTitle.withoutEvent` takes off before anything is compared
or sent. Its cover comes from `CoverTable`, which the app ships in `PublishedAdventures`' `adventures.json`: the some 460
adventures of the four campaigns that have no number on the Sessions tab (standalone adventures, Adventure Path
volumes, modules, one-shots, and each season's intro, which only Warhorn numbers), under Warhorn's names.
`CoverTable.cover(of:in:)` takes the entry whose name is most like the session's: the same name key, or else the
most letters of the entry's parts (the stretches between its punctuation, twelve letters or more) that the
session's name has, so that a volume of an Adventure Path gets its own cover and not the first volume's.
`LevelTable` reads the same rows more strictly, since wrong levels would change a character: an adventure whose name is
only alike has none, nor has a number or name that two adventures of different levels share.
`scripts/update-adventures.sh` (`make adventures`) rewrites the table from Warhorn's catalog; it is run before each
release, and its changed rows are read. Warhorn's `globalScenarios` can't be listed
by campaign and returns the entries events make for themselves too (over 15,000), so the script searches for
each prefix Warhorn starts a name with instead, and the app doesn't list the catalog itself.

The same search answers with the adventure's levels. `CoverFinder.facts(of:)` keeps them, as an `AdventureRow` like the
shipped table's, when the entry has none of its own and the number is the same (`hasSameNumber`), and
`CharacterStore` saves them in `AccountSnapshot.learnedLevels`, where a newer row replaces the one with its number
(`corrected(by:)`). `CharacterStore.rebuild` reckons with `LevelTable.bundled.learning(_:)`, in which a learned row counts
only where the shipped rows have none. New rows rebuild the roster. A version that doesn't know the field drops it when
it saves the account, and the next pass brings the levels back. `WarhornSearch` gives an entry no levels when Warhorn has
its number under two titles that disagree.

The pass is a task of its own: the refresh, and so signing in, doesn't wait for it. A first pass over some sixty
adventures takes about a quarter of a minute, later ones a request or two. One pass runs at a time, and an
adventure that is new while it runs waits for the next refresh. The covers are added to the account as it is
when the pass ends, which loading it again meanwhile may have replaced, and saved then. Signing out cancels the
pass, which then keeps nothing. A pass asks for at most `coversPerPass` adventures, those without a cover first, to stay well inside the
requests Warhorn allows; the rest follow on later refreshes. A numbered adventure the catalog doesn't list is
asked for again on the next refresh; an error stops the pass quietly. `AccountSession.startCovers` gives the
user's own store its finder at launch, and waits for that first pass, which also covers an account saved by an
earlier version. Covers are not synced: like the account, each device looks them
up itself. `SessionHeader` and the finder's list of the player's own adventures read them from the store.

Paizo has worded an adventure's levels many ways ("1st- through 4th-level", "levels 1–4", "5th to 9th level
characters (Tiers: 5–6 and 8–9)", "for 5th-6th level characters"); `AdventureClassifier.levelRange` reads them all,
for every session.

## Interface

A `NavigationSplitView`: campaigns, then characters (portrait, level, XP bar), then a detail view (header,
reputation grid, adventures table with a track override menu, boons, settings). The sidebar's order and filters (R3.10) are
`CharacterRoster.sections(sortedBy:filter:)` in the Kit, with `CharacterSort` and `CharacterFilter`, so they are
unit-tested; the sidebar keeps the choices in the user defaults (`characters.sort`, `characters.hiddenGames`,
`characters.levels.lowest` and `.highest`, through `CharacterListChoices`) and shows them in `CharacterListMenu`. The
menu in it is drawn again only when one of its own values changes, since an iPhone closes an open submenu when its menu
is drawn again. Each faction's tile in the grid
(`ReputationTile`) has its status under its name, and says in its help tag how far the next one is (R2.10). The table's title cell carries a
small gray caption, "Scenario · 4 XP (4 lost) · 2 Rep" (`SessionCaption`), instead of kind, XP and reputation columns.
Adventures, Gold/Credits & Purchases, Boons and Your Notes and Corrections each fold away under their title
(`CollapsibleSection`); whether each is folded is kept in the user defaults (`section.<id>.collapsed`), for every
character and across launches. The ledger's balance stays on the title line while it is folded. The reputation grid
folds the same way (`CollapsibleTitle`, `section.reputation.collapsed`) but without the section's frame, so the
painted banners still hang free; folded, it shows `FactionAbbreviation.summary` (R2.10a). "Who Can Play..." is a sheet, on the
iPad as large as a page (`.presentationSizing(.page)`, #305), and on the Mac a `Window` (`FinderWindow`, R3.12), whose
picks `CharacterPicks` takes to the main window used last: a
search field, a campaign picker when the roster has more than one, a line saying what the list holds when that
isn't every match, and the adventures with their covers (`CoverArt`). A session's details show
the cover beside the title once it is known.

The detail column is a `NavigationStack`: an adventure's title in the table pushes `SessionDetailView` (R3.6),
which looks its session up in the store by ID on every update, so a changed track or a refresh shows there too. It
reads like a message: `SessionHeader` (the adventure as the subject, the Game Master as the sender, the date),
`SessionFacts` (each value the row abbreviates, with the sentence that explains it, from `SessionFactText` and
`SessionExplanation`, which the table's help tags share) and `ChronicleSheetSection`. That draws the sheet's first
pages full width (`ChroniclePageImages`, PDFKit thumbnails made off the main actor) and opens Quick Look on a tap;
its menu is the table's `ChronicleMenu` with a different label. `chronicleFiles` counts a sheet iCloud has not
brought to this device yet as attached (`hasFile` sees its placeholder), so before drawing, and before the menu's
Open, `waitUntilOnDevice` starts the download and checks every quarter second until `isOnDevice` (the file is
there and its `ubiquitousItemDownloadingStatus` isn't `.notDownloaded`). The section says it is downloading
meanwhile, and after `ICloudDownload.longest` (a minute) offers to try again. `locateChronicleFiles()` builds `chronicleFiles` at
launch, when the library is known, after a refresh and after `applyRemote`, whose unreported sessions and sheet
readings can name sheets this device hasn't placed. A sheet iCloud Drive brings or takes away while the app runs is
seen by `ICloudDocumentsWatcher`, an `NSMetadataQuery` over the app's iCloud documents that `AccountSession` starts
for an iCloud library: after a burst of changes (half a second) it looks again in the live store. The window also
looks again whenever its scene becomes active (#19). Boons work the same way:
`BoonFileButtons` shows a spinner while it brings a PDF down for Open or Print, and a crossed-out cloud if it
doesn't arrive. Above the boons, "Ready to Claim" lists the free rewards that are waiting (R3.9,
`ClaimableRewardsList`); `ClaimSparkle` is the same list behind a sparkle, in a popover (a sheet on the iPhone), on
the adventure's row, the faction's tile and the Boons title, and the sidebar has a still one. The claims come from
`CharacterStore.claimableRewards`, worked out when the account or the lists change. Both libraries get this, and `hasFile` and the coordinated write, from `ICloudDocumentLibrary`.
Share hands over the file as it is, since `ShareLink` gives nothing to wait in. The demo account attaches a
made-up sheet to its newest session (`DemoChronicles`), so the demo and the UI tests show one.

The ledger (`WealthSection`) sits between the adventures and the boons, for second edition campaigns only. Each group
has its name in bold across the columns (`GroupTitle`; "Before the First Adventure" for starting gear) and opens with a
`MoneyField` for the starting funds or what the adventure gave, labeled as the chronicle has it ("Gold earned", "Credits
earned"; the hint is only a placeholder), then its sales and purchases with the running balance. It reads like a
spreadsheet: column titles ("Treasure & Earned Income", or "Credits & Earned Income" in Starfinder; "Bought & Sold";
"Balance"), fixed-width number columns (`LedgerColumn`) so the amounts line up, stripes that alternate across the whole
ledger, and red for any negative amount (`MoneyText`). An item that may not be Society legal has an orange warning sign
(`LegalityWarning`) whose reasons show on hover and, for touch, in a popover when tapped. The popover and the
purchase's menu open `AccessLinkPicker` (R5.10), a sheet listing the boons or, on its second tab, the Chronicle Sheets
that `AccessLinkOptions` offers, by character, with a search field; a boon that covers another purchase is dimmed and
asks before it moves. A linked purchase has a green check instead (`AccessCheck`), whose popover says what is waived
and unlinks it, and `BoonRow` says what a boon is used for. A purchase's menu edits, links or unlinks,
sells, moves or removes it; a sale's menu moves or undoes it. Both lines are also `.draggable` onto any group's
`.dropDestination`; the menu is the way in for the keyboard, VoiceOver and the iPhone. `PurchaseEditor` takes the item,
its quantity (a short field with a stepper) and the price of one on one line, the price dropping below when the pane is
too narrow, and lists up to eight matches from `ItemPriceList` right under its field, as plain rows rather than a popover, so focus behaves on the
Mac and the iPad. A picked item's price stays editable; `PriceNote` shows the item data's price when it is overridden,
or says that an unmatched name is a custom item. A line falls to two rows (`LedgerLineArrangement`,
which goes by the columns' widths and makes each part once, #311) where one doesn't fit, and at
the accessibility text sizes its name, note, amount and balance stand under one another, without column titles. The
demo gives Valeria and Zix-7 ledgers (`DemoWealth`) through the in-memory repository's starting settings; Zix-7's
uncommon drone is linked to his boon.

A paper sheet is scanned with tabletop-kit's `DocumentScanner` (its `document-capture` spec), made from this app's
own. It is VisionKit's document scanner, which finds the sheet's edges, straightens it, and has its own review screen
to rotate, crop or rescan each page. The kit makes the pages upright, caps their longer side at 3300 pixels (300 dpi)
and puts them into a PDF. That is still finer than what text recognition gets (`SheetPage.recognitionWidth`). The
scanner is iOS only and isn't offered where the device has no camera, such as the Simulator.

A PDF the user picks or drops doesn't go through the kit: `DocumentPDF.document(from:)` writes a new PDF from its
pages, and the app keeps the player's chronicle byte for byte as they got it (`PDFFile`). The app's menu also keeps
its own flags, so that the row that presents the scanner or the picker stays alive until the confirmation has the
sheet (`presentsFromRow`).

### The toolbar and the app's own symbols

The main window's toolbar has "Who Can Play…", "Show Your Organized Play ID" (`person.text.rectangle`, R1.17)
and Refresh. "Who Can Play…" has the app's own symbol: a chronicle
sheet beside a magnifying glass with a person in it. No system symbol says "which of my characters can play
this", and the one used before (`person.2.badge.gearshape`) read as account settings.

- The symbol is an SF Symbols template (Ultralight, Regular and Black, from which the system makes the other
  weights), so a toolbar sizes and tints it like a system symbol on the Mac, the iPad and the iPhone.
- It lives in `ChronicleKeeperUI/Resources/Symbols.xcassets`, the package's only asset catalog, as
  `who.can.play`, and is loaded with `Image("who.can.play", bundle: .module)`. Both builds compile the catalog:
  Xcode for the iPhone and iPad, and `swift build` for the Mac, whose resource bundle `scripts/build-app.sh`
  copies into the app.
- **The Mac's dimmed buttons were the build, not the toolbar.** On a Mac build made on this machine both buttons
  looked disabled: gray 172 in a window in front, beside the system's own sidebar button at 99. The cause was the
  number the build writes into the binary for the SDK it was built with. Swift Build, the default engine of
  `swift build` from Xcode 27 on, writes the deployment target (14.0) there. macOS reads it to choose how an app
  looks, and takes 14.0 to mean an app from before the current design: the old flat toolbar, whose buttons keep
  the dimmed look of a background window once the app is in front. tabletop-kit's `scripts/stamp-sdk.sh`, which
  `scripts/build-app.sh` runs before signing, writes the SDK's real version back, and does nothing to a binary
  that already has it.
  - Checked by re-marking one build both ways and launching each several times: marked 14.0, pale every time;
    marked 27.2, the current toolbar and dark buttons every time.
  - The TestFlight and App Store builds so far were made with Xcode 26.5, whose `swift build` writes the SDK's
    version (26.5), so they never showed this. They would from the first release built with Xcode 27.
  - Redrawing the buttons when the window becomes active also hid the symptom. It was tried and taken out: it
    left the app in the old design.

## Artwork

Rexard art may be used inside the app only through the private `toolkit-artwork` submodule (`Artwork/`), never
committed here; builds without it fall back to SF Symbols. The icon is drawn in code.

`scripts/add-artwork.sh` writes the art, today the rosette beside Fame, into `ChronicleKeeperUI`'s resources as a
gitignored file, from `Artwork/rexard` or the full packs beside the checkout. The app and archive builds run it
first. With `REXARD_PACKS` named the art is required, which is how the release workflow builds: it fetches the
submodule with the `ARTWORK_SSH_KEY` secret, a read-only deploy key, and fails without the art. CI fetches it when
the secret is there, so pull requests from forks build with the symbol.

Purchases, sales and the editor's suggestions show each item's Rexard icon (`ItemIcon`), the one Field Guide shows
before any item cards are read. `scripts/item-icons.py` writes the committed table
`ChronicleKeeperLedgerUI/Resources/ItemIcons/item-icons.tsv` (item id, Rexard picture, icon file) from the equipment rows of
Field Guide's `icon-map.tsv`; run it after a Field Guide import. `toolkit-artwork` keeps every picture that map names,
so the submodule holds them all. `add-artwork.sh` makes a 64-pixel HEIC of each picture once (about 1,400, some 3 MB),
gitignored beside the table; a picture missing from the packs only leaves its items without an icon. It converts
them a few hundred to a `sips` process: on GitHub's runners every `sips` process started after the first thousand
waits 15 seconds, which once made the store build two hours longer. Items without
an icon, custom items and builds without the art show Field Guide's equipment symbol. The demo's purchases carry
the item data's ids so they show theirs.
