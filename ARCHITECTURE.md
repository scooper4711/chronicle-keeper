# Architecture

How Chronicle Keeper for Mac, iPad and iPhone is put together. Read from the code at commit `5e9dc1e`. The details of each part are in the [design](docs/specs/chronicle-keeper/design.md), and what the app has to do is in the [requirements](docs/specs/chronicle-keeper/requirements.md).

## In short

Chronicle Keeper reads a player's Organized Play account from paizo.com and never changes anything there. It adds what the player tells it: corrections, notes, gold, purchases and chronicle sheets. From the two together it works out each character's level, reputation and gold, every time anew. Only the player's own part syncs, through their iCloud; each device reads paizo.com for itself. The Mac app and the iPhone and iPad app are the same code with two small starters.

## Components

### The websites it talks to

An arrow means "sends requests to".

```mermaid
flowchart LR
  App["Chronicle Keeper"] --> Paizo["paizo.com"]
  App --> Demiplane["Demiplane"]
  App --> Warhorn["Warhorn"]
  App --> Covers["Paizo's image servers"]
```

| Website | What for |
| --- | --- |
| paizo.com | Signing in, characters, sessions, boons, reward lists, the ID card |
| Warhorn | The catalog of published adventures: names, levels, and where a cover is |
| Paizo's image servers | The covers themselves |
| Demiplane | A character's portrait, when the player asks for it |

### Where it keeps data

An arrow means "keeps data in".

```mermaid
flowchart LR
  App["Chronicle Keeper"] --> Files["Files on this device"]
  App --> Keychain["Keychain"]
  App --> CloudKit["iCloud database"]
  App --> Drive["iCloud Drive"]
```

Without iCloud in the build or on the device, what would go there stays in files on the device.

### What it uses of tabletop-kit

[tabletop-kit](https://github.com/scooper4711/tabletop-kit) is the code the Tableside Toolkit's apps share.

| Kit package | What for | Used by |
| --- | --- | --- |
| OrganizedPlay | paizo.com's queue and retries, Warhorn's catalog, campaigns | ChronicleKeeperKit, ChronicleKeeperDemo, PublishedAdventures |
| TablesideAccounts | The kept password and the sign-in form | ChronicleKeeperKit, ChronicleKeeperUI |
| PictureText | Reading text in a picture | ChronicleKeeperKit |
| TablesideShared | Small shared helpers | ChronicleKeeperKit, ChronicleKeeperUI |
| PaintedSkins, ArtPieces | The painted look | The UI packages, ChronicleKeeperSkinsExport |
| DocumentCapture | Scanning a paper sheet | ChronicleKeeperUI |
| AppNotices | About and the licenses | ChronicleKeeperUI |
| Bestiary, CreatureImport, SourceAttribution | Making the item price list | ItemPriceImport, which isn't in the app |

Two other libraries are from outside: [SwiftSoup](https://github.com/scinfu/SwiftSoup), which reads paizo.com's pages, and [ZIPFoundation](https://github.com/weichsel/ZIPFoundation), which opens and makes zip archives.

### What it gives and takes

While it runs, it takes nothing from another app and gives nothing to one. At build time there are two exchanges:

- **From Field Guide:** which icon each item has (`scripts/item-icons.py`).
- **To Chronicle Keeper for Android**, a port of this app: a bundle of the item prices, icons and painted skins (`scripts/make-android-bundle.py`).

How the apps work together is in tabletop-kit's [COOPERATION.md](https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md).

## Dependency graph

From `Package.swift`, with `swift package dump-package`. An arrow means "depends on". The Xcode project of the iPhone and iPad app depends on ChronicleKeeperUI, as the Mac's `ChronicleKeeper` does. In the diagrams, a name that starts with a dot has `ChronicleKeeper` in front: `.UI` is ChronicleKeeperUI.

### The app

```mermaid
flowchart BT
  Start["ChronicleKeeper"] --> UI[".UI"]
  UI --> Ledger[".LedgerUI"]
  UI --> Demo[".Demo"]
  UI --> Notice["LevelNotice"]
  UI --> Skin[".SkinUI"]
  Ledger --> Skin
  UI --> Kit[".Kit"]
  Ledger --> Kit
  Demo --> Kit
  Notice --> Kit
  UI --> Picks["CharacterPicks"]
  Notice --> Table["PublishedAdventures"]
  Kit --> Table
  Kit --> Kept["KeptFields"]
  Kit --> Numbers["ChronicleNumbers"]
  UI --> Numbers
```

The logic is in ChronicleKeeperKit. The ledger is a package of its own to keep both UI packages small. The demo account and the one-time notice about levels are packages of their own so that the logic doesn't know them. CharacterPicks is one so that it can be tested without a window. KeptFields keeps what a newer version saved and this one doesn't know; it knows nothing of the app. ChronicleNumbers counts Chronicles and settles a day's order by their numbers.

Two packages are ready for backups and imports, and the app doesn't use them yet (#310). RecordFiles writes a player's records to CSV files and reads them back. ZipFiles opens and makes zip archives, and knows nothing of the app.

### The tools that aren't in the app

They write files for the build.

```mermaid
flowchart TB
  Prices["ItemPrices"] --> Import["ItemPriceImport"]
  Import --> Kit[".Kit"]
  Export[".SkinsExport"] --> Skin[".SkinUI"]
```

## Subsystems

The overview comes first. An arrow means "calls".

```mermaid
flowchart TB
  Screens["Screens"] --> Store["Account store"]
  Store --> Paizo["Paizo client"]
  Store --> Storage["Storage"]
  Store --> Sync["Syncing"]
  Paizo --> Rules["The rules"]
  Storage --> Rules
  Sync --> Rules
```

"The rules" are five subsystems: Progress, Ledger, Chronicle sheets, Rewards and the Adventure catalog. The Screens and the Account store use them too. In the table, the module names are without `ChronicleKeeper` in front. Syncing also calls back into the Account store, which it hands what other devices changed.

| Subsystem | Responsible for | Not responsible for | Module | Runs on |
| --- | --- | --- | --- | --- |
| Progress | Which sessions a character has, and the XP, level and reputation they give | Where sessions come from | Kit | Anywhere |
| Ledger | Gold, purchases, what is Society legal, item prices | Drawing the ledger | Kit | Anywhere |
| Chronicle sheets | Reading a sheet, checking it, finding its session | Keeping the PDF | Kit | Anywhere |
| Rewards | Which free rewards a character may claim | Claiming them: the player does that on paizo.com | Kit | Anywhere |
| Adventure catalog | Published adventures, covers, "Who can play…?" | The player's own record | Kit, PublishedAdventures | Anywhere; Warhorn's answers are awaited |
| Paizo client | Signing in, reading paizo.com's pages | Keeping what it read | Kit | An actor of its own |
| Storage | Files and PDFs, on the device and in iCloud Drive | What the data means | Kit | Its caller; finding iCloud Drive runs in the background |
| Account store | What the app shows now, and every change to it | Working anything out itself | Kit | Main actor |
| Syncing | The player's own data on all their devices | paizo.com's data, and PDFs | Kit | An actor of its own |
| Screens | Showing it and taking input | Rules and files | UI, LedgerUI, SkinUI | Main actor |

### The rules

The three at the center use each other in a circle: a session's XP can depend on the ledger's choices, the ledger holds what was read from sheets, and a sheet is checked against both. An arrow means "uses types of".

```mermaid
flowchart TB
  Rewards["Rewards"] --> Progress["Progress"]
  Catalog["Adventure catalog"] <--> Progress
  Progress <--> Ledger["Ledger"]
  Progress <--> Sheets["Chronicle sheets"]
  Ledger <--> Sheets
```

None of it knows a file, a website or iCloud, with one exception: the catalog's search and covers ask Warhorn.

### Progress

**In:** `Models/`, `Roster/`, `Progress/`, `Rules/`, and how an adventure's kind and levels are told, in `Parsing/`. **Owns:** no files and no state. **Called by:** the Account store, which builds a new roster after every change.

The roster sorts sessions to characters, then has each character's progress worked out. `EventDates` works out the day for a session paizo.com gives none for, and `UnreportedSessions` adds the ones known only from a sheet. An arrow means "calls".

```mermaid
flowchart LR
  Roster["CharacterRoster"] --> Calculator["ProgressCalculator"]
  Calculator --> Credit["CreditApplier"]
  Credit --> Rules["CampaignRules"]
  Calculator --> Duplicates["DuplicateCredits"]
  Roster --> Matcher["CharacterMatcher"]
  Roster --> Dates["EventDates"]
  Roster --> Early["UnreportedSessions"]
```

### Ledger

**In:** `Wealth/`. **Owns:** the shipped item prices. **Called by:** the Ledger screens and the Account store.

The ledger is worked out from the player's purchases each time it is shown. An arrow means "reads".

```mermaid
flowchart TB
  Book["WealthLedger"] --> Legal["PurchaseLegality"]
  Book --> Wealth["CharacterWealth"]
  Links["AccessLinkIndex"] --> Wealth
  Legal --> Access["SocietyAccess"]
  Wealth --> Purchase["Purchase"]
```

`AccessLinkIndex` says which boon or sheet makes a purchase legal, across all characters. `ItemPriceList` stands apart: only the purchase editor asks it.

### Chronicle sheets

**In:** `Sheets/`. **Owns:** no files and no state. **Called by:** the Account store, and the screen where the player confirms a sheet.

A sheet is read on the device, from the PDF's own text first and by text recognition when that gives no reward. An arrow means "passes on to".

```mermaid
flowchart TB
  Reader["The PDF"] --> Text["PDFTextLines"]
  Reader --> Picture["TextRecognizer"]
  Text --> Interpreter["SheetInterpreter"]
  Picture --> Interpreter
  Interpreter --> Reading["SheetReading"]
  Reading --> Checker["SheetChecker"]
```

`SheetReader` runs these steps, up to the reading. `PendingSheetMatcher` finds the session for a sheet that was added before paizo.com listed it. Whatever can't be read for certain stays empty; it never guesses.

### Rewards

**In:** `Rewards/`. **Owns:** no files and no state. **Called by:** the Account store.

An arrow means "uses".

```mermaid
flowchart TB
  Eligibility["RewardEligibility"] --> Parser["RewardRequirementParser"]
  Parser --> Requirement["RewardRequirement"]
  Eligibility --> Record["CharacterRecord"]
```

### Adventure catalog

**In:** `Catalog/`, `CatalogConnection`, and the package PublishedAdventures. **Owns:** the shipped table of adventures. **Called by:** "Who can play…?" and the Account store.

Two askers share one search. An arrow means "calls".

```mermaid
flowchart TB
  Screen["Who can play…?"] --> Finder["AdventureFinder"]
  Screen --> Search["WarhornSearch"]
  Covers["CoverFinder"] --> Search
  Screen --> Catalog["AdventureCatalog"]
  Search --> Catalog
  Search --> Connection["CatalogConnection"]
```

### Paizo client

**In:** `Networking/` without Demiplane's part, the page parsers in `Parsing/`, and `Card/`. **Owns:** the sign-in session, in memory. **Called by:** the Account store.

Every request passes one queue, so paizo.com gets one at a time. An arrow means "calls".

```mermaid
flowchart LR
  Client["OrganizedPlayClient"] --> Paced["PacedHTTPClient"]
  Paced --> Http["URLSessionHTTPClient"]
  Paced --> Queue["PaizoQueue"]
  Client --> Password["KeptPassword"]
  Client --> Parsers["Page parsers"]
```

`KeptPassword` and `PaizoQueue` are the kit's. The kept password goes out only through `KeptPassword`.

### Storage

**In:** `Storage/`. **Owns:** the files; see "What is stored where". **Called by:** the Account store. Syncing uses it for portraits.

Plain files and synced PDFs go separate ways. An arrow means "writes to".

```mermaid
flowchart LR
  Files["FileCharacterRepository"] --> Folder["The app's folder"]
  Portraits["PortraitStore"] --> Folder
  Sheets["ChronicleLibrary"] --> Drive["iCloud Drive"]
  Boons["BoonLibrary"] --> Drive
```

Where there is no iCloud Drive, both libraries write to the app's folder instead.

### Account store

**In:** `Store/`, and Demiplane's part of `Networking/`. **Owns:** what the app shows: the roster, the files found, what is under way, the last error. **Called by:** all screens, Syncing and the demo.

`AccountSession` decides whose data is shown, and `CharacterStore` holds it. An arrow means "calls".

```mermaid
flowchart TB
  Session["AccountSession"] --> Client["OrganizedPlayClient"]
  Session --> Store["CharacterStore"]
  Session --> Sync["SettingsSync"]
  Store --> Repository["CharacterRepository"]
  Store --> Roster["CharacterRoster"]
```

The user's own store is kept for the whole run. The demo is a second store with made-up data in memory, so it reaches neither paizo.com nor the user's files.

### Syncing

**In:** `Sync/`. **Owns:** what was last agreed with iCloud. **Called by:** the Account store.

`SettingsSync` only passes things on. The decisions are in `SettingsSyncCore`, which tests can reach. An arrow means "calls".

```mermaid
flowchart LR
  Sync["SettingsSync"] --> Core["SettingsSyncCore"]
  Core --> Merge["SettingsMerge"]
  Merge --> Wealth["WealthMerge"]
  Core --> Record["SettingsRecord"]
  Sync --> Engine["CKSyncEngine"]
  Sync --> File["SyncLedgerFile"]
```

### Screens

**In:** ChronicleKeeperUI, and ChronicleKeeperLedgerUI for the ledger. **Owns:** which parts are folded, and the list's sorting and filters. **Called by:** the two starters.

An arrow means "shows".

```mermaid
flowchart TB
  Window["MainWindow"] --> Detail["CharacterDetailView"]
  Window --> Sidebar["CharacterSidebar"]
  Window --> Finder["AdventureFinderView"]
  Finder -->|"a pick, on the Mac"| Picks["CharacterPicks"]
  Picks --> Window
  Detail --> Table["AdventuresTable"]
  Detail --> Ledger["WealthSection"]
  Detail --> Boons["BoonsSection"]
  Picks ~~~ room[" "]
  style room fill:none,stroke:none
```

`AdventureFinderView` is "Who can play…?". On the iPad and the iPhone it is a sheet over the main window. On the Mac it is a window of its own, `FinderWindow`, and `CharacterPicks` takes a pick to the main window used last. An adventure's title in the table opens its own page, `SessionDetailView`. `WealthSection` is the only way into the ledger's package. The ledger never imports ChronicleKeeperUI.

## How data moves

### A refresh

What paizo.com says replaces what it said before. What the player added isn't touched.

```mermaid
sequenceDiagram
  participant S as Store
  participant P as Paizo client
  participant F as Files
  S->>P: Read the account
  P-->>S: Characters, sessions, boons
  S->>F: Save account.json
  S->>S: Build the roster
  S->>P: Get the ID card
  S->>P: Start boon PDFs
```

The store then starts reading the reward lists, if they are due, and looking up covers. The refresh doesn't wait for boons, rewards or covers. When reading fails, the saved data stays as it was.

### A change that syncs

The device saves first and sends afterward.

```mermaid
sequenceDiagram
  participant S as Store
  participant Y as Syncing
  participant I as iCloud
  S->>S: Save the files
  S->>Y: Character changed
  Y->>Y: May it go up?
  Y->>I: Send the record
  I-->>Y: Saved
  Y->>Y: Note what both have
```

### A change from another device

Three copies are compared: this device's, the other's, and the one both last agreed on.

```mermaid
sequenceDiagram
  participant I as iCloud
  participant Y as Syncing
  participant S as Store
  I->>Y: Changed records
  Y->>Y: Merge them
  Y->>S: Apply the result
  S->>S: Save, build the roster
```

If the merge kept something iCloud doesn't have yet, it goes up again.

## Rules that hold it together

- **paizo.com is only read.** The app never submits a form there but the sign-in.
- **ChronicleKeeperKit has no screens.** It imports no SwiftUI, and nothing from the UI packages.
- **ChronicleKeeperLedgerUI never imports ChronicleKeeperUI.** It gets what it needs handed in.
- **PublishedAdventures knows nothing of the player.** It uses only the kit's types.
- **paizo.com's data and the player's data are never in one file**, so a refresh can't touch what the player wrote.
- **Nothing worked out is saved.** Levels, XP and balances are worked out anew.
- **What can't be read is never written over.** Saving and syncing stop until it can be read.
- **A new decision about syncing goes into `SettingsSyncCore`**, not `SettingsSync`, which no unit test reaches.
- **Only `ChronicleKeeperApp.swift` makes the Keychain's store.** A lint rule checks that.
- **A package has at most 5,000 lines of code.** CI checks that, with one exception so far; see "Where it should go".

## What is stored where

A change to the code must keep all of this readable. `Tests/SavedFormats` has the files each released version wrote, and a test reads them with today's code.

"The app's folder" is `Chronicle Keeper` in Application Support.

| What | Where | Owner | Who else reads it |
| --- | --- | --- | --- |
| paizo.com's data, with covers and learned levels | `account.json` in the app's folder | Storage | Older and newer versions |
| The ID card | `card.pdf` in the app's folder | Storage | |
| Reward lists | `rewards.json` in the app's folder | Storage | |
| Notes, corrections, track, starting level, sheet link | `settings.json` in the app's folder | Storage | Older and newer versions |
| Gold, purchases, sheet readings, replays, Chronicle numbers typed by the player | `wealth.json` in the app's folder | Storage | Older and newer versions |
| Portraits | `Portraits` in the app's folder | Storage | |
| What was last agreed with iCloud | `sync-state.json` in the app's folder | Syncing | |
| The player's own data, by character number | iCloud, private database, record type `Character` | Syncing | The player's other devices, also with other versions |
| Chronicle sheets and character sheet files | `Chronicles` in iCloud Drive, or in the app's folder | Storage | The player's other devices; the player, in Files |
| Boon PDFs | `Boons` in iCloud Drive, or in the app's folder | Storage | The player's other devices; the player, in Files |
| Email address and password | Keychain | The kit's `KeptPassword` | The player's other devices, with iCloud Keychain |
| Whether paizo.com refused the password | The app's settings | The kit's `KeptPassword` | |
| Folded parts, sorting, filters, look | The app's settings | Screens | |
| Whether the notice about levels was shown | The app's settings | LevelNotice | |

Two keys hold the player's data together:

- **The character number** names the settings, the iCloud record and the sheets' folder.
- **`PlayedSession.keyWithinCharacter`** (event and session number) files the gold, corrections, readings and sheets of a session. A change to how it is made needs a move of everything stored under it.

## Where it should go

A proposal, without a date.

**ChronicleKeeperKit is too big:** 6,893 lines of code, against the limit of 5,000. It holds two things that are easy to tell apart. One is what a record means. The other is where it comes from and where it is kept.

The proposal is one cut between them. An arrow means "depends on".

```mermaid
flowchart TB
  Screens["The UI packages"] --> Account["ChronicleKeeperAccount"]
  Screens --> Kit["ChronicleKeeperKit"]
  Account --> Kit
  Account --> Soup["SwiftSoup"]
  Kit --> Table["PublishedAdventures"]
```

| Package | Subsystems | Lines |
| --- | --- | --- |
| ChronicleKeeperKit | Progress, Ledger, Chronicle sheets, Rewards, the catalog of the player's own adventures | 3,523 |
| ChronicleKeeperAccount (new) | Account store, Paizo client, Storage, Syncing, the catalog's search and covers | 3,425 |

- **Why here:** nothing below the line names anything above it. That was found by searching, not yet by compiling.
- **What it gains besides size:** the rules can't reach a website, a file or iCloud, because their package no longer has the means.
- **What stays as it is:** Progress, Ledger and Chronicle sheets keep using each other. They describe one record, and cutting them apart would only move the circle.
- **What must not change:** everything under "What is stored where".
- **Chronicle Keeper for Android gets the same line**, so that the port stays easy to follow.

A package of its own for the Paizo client was considered and left for later. Turnkeeper reads paizo.com too, so that line should be drawn once for both.
