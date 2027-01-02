# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- About links to the privacy policy, and so does the Help menu on the Mac
- Every adventure shows its Chronicle number. The app counts them, and an adventure's page lets you type the number on
  your Chronicle; the count goes on from there. When you played more than once in a day, the numbers you typed decide
  which adventure counts first, which can change a character's level

### Changed
- Who Can Play… is larger on the iPad, so more adventures and characters fit
- Who Can Play… is a window of its own on the Mac: move it, resize it, and keep it open while you look at characters
- A character with many adventures opens faster, and an amount being typed in Gold & Purchases stays in its field when
  the window changes size
- Gold & Purchases says what an adventure's level means: "Played at level 3, reached level 4" instead of "Level 4"

### Fixed
- A chronicle sheet whose page can't be shown says so, and what you can do with it
- The demo no longer offers to load a portrait from Demiplane, since the demo works without the network
- On iOS 18 in the painted look with a light screen, the title and the Back button stay white after going back from a
  session to the character's page. The title was black on dark brown
- "Who can play…?" lists scenarios in the order of their numbers, however paizo.com writes their titles: some came
  after all the others
- On the iPhone, From Level and To Level stay open in the character list's sort and filter menu. They closed by
  themselves when the list was updated, such as at the end of a refresh
- When you delete Chronicle Keeper's data in iCloud's storage settings, it stays deleted: the app no longer uploads its
  copy again at the next launch. It keeps what is on the device and says that syncing is paused, and Accounts has a
  button to turn it back on. A device with an older version of the app still uploads its copy
- At the largest text sizes on a small iPhone, an adventure's page fits the screen: its left edge was cut off

## [1.5.0] - 2026-12-31

### Added
- GM credit below the adventure's levels, or the Chronicle of a pregen above 1st level, given to a 1st-level
  character can be applied at once, with gold as if at 1st level, or held until the character reaches that level,
  as the Guide to Organized Play allows
- A Sell Inventory button beside Add Purchase lists what the character bought before that adventure and still has,
  so several things can be sold at once, with the total shown first
- A session's page can say it was played with a pregen, and at which level: its credit then waits until the
  character reaches that level, as the Guide to Organized Play says, or applies at once for a 1st-level character
- Gold & Purchases has an "Income earned" line under each adventure's gold, for income earned after the session
  that isn't on the chronicle sheet, such as Earn Income in downtime
- The Reputation section on a character's page folds away like the others, leaving one line with each
  faction's short name and its reputation (EA 12 · GA 4 · Fame 56)
- "Show in Finder" on the Mac, and "Show in Files" on iPad and iPhone, beside the Adventures and Boons titles
  opens the folder with the character's chronicle sheets or boons
- The character list can be sorted by number, name, level or last played, filtered to some games or a range of
  levels, and searched by name or number
- A session that waits because it was played below its adventure's levels can count from when it was played: choose
  When Played under Applies on its page. The page and the character's list then say that it counts below its levels
- On iPad and iPhone, About shows which version of the app it is, as text that can be copied
- About credits Rexard for the item icons, the rosette beside Fame and the painted look's art

### Changed
- Played As offers only levels 1, 3 and 5, the pregens there are. Another level you chose before still counts until you
  pick a different one
- On an adventure's page, Track, Played As and Applies are buttons, so it shows that they can be changed
- Starfinder Society's first-season scenarios show the same short title as every other adventure
- Chronicle Keeper names itself to paizo.com as Chronicle Keeper only, instead of as Safari
- Adventure covers are shown whole, with square corners, instead of cropped to fit their frame

### Fixed
- Adventures that paizo.com gives no description for now have their levels, as they ship with the app. A chronicle
  played below them is then held until the character reaches them, as the Guide to Organized Play says, so a
  character's level or XP can change. The app lists those sessions once, and each one opens its page
- A chronicle sheet you added before paizo.com lists its session is held the same way: the app now knows the levels of
  its adventure from the number alone
- An adventure newer than the app gets its levels from Warhorn after a refresh, where paizo.com gives none. A
  chronicle played below them is held the same way, and the session's page says that the levels are from Warhorn
- With hundreds of sessions, the app no longer stops for seconds when it opens, refreshes or saves a change: it
  looks for adventures played twice much faster, and finds the same ones
- When what was last synced with iCloud can't be read, Chronicle Keeper no longer passes over it in silence, which
  could put an older note or amount over a newer one from another device: it keeps what it can still read, tries
  again later, or tells you that syncing started over
- At the largest text sizes, each adventure on a character's page shows its date, level, track and XP under one
  another, instead of side by side and broken up letter by letter, and a section's buttons go under its title
- At the largest text sizes, a character's name goes under the portrait, and each line of Gold & Purchases shows its
  name, amount and balance under one another, instead of breaking inside words
- At the largest text sizes, the list of characters shows each name in full, under the portrait, and is wider on an
  iPad, instead of cutting names to a few letters
- On a character's page, a long adventure title is no longer cut off where there is room for a second line, and
  amounts in Gold & Purchases all have the same size
- At the largest text sizes on an iPhone, the form that adds a purchase stays on the screen, with its price, Add
  and Cancel in reach
- The note that a purchase is a custom item, one the item data doesn't have, is shown whole on an iPhone instead of
  being cut off
- When paizo.com moves a session to another of your characters, what you kept for it (its chronicle sheet, gold,
  income, corrections and Replay) moves in one save, so quitting the app at the wrong moment can no longer lose it
- On an iPad in landscape and on an iPhone, Starting gold, Gold earned and Income earned (or credits) keep their
  label beside the field
- An account with Adventure Card Society sessions can refresh again. Those sessions aren't shown, as before
- When paizo.com refuses your password, Chronicle Keeper no longer sends it again by itself, not even the next time
  you open the app, and says to update it under Accounts. When paizo.com's answer gets lost, it no longer sends the
  same password again and again, and a password you just typed goes out only when you press Sign In
- When paizo.com drops the connection, Chronicle Keeper says that paizo.com didn't answer, instead of that you are not
  connected to the internet
- A session whose number paizo.com writes with commas, such as 1,234,567, keeps its own number instead of
  being read as session 0, and what you kept for it moves along with it. If one character played two such
  sessions in the same event, what you kept for them was shared and can't be told apart: nothing of it is deleted,
  but it isn't shown any more, so add the chronicle sheet and its values again to the right session
- An adventure's title no longer disappears when its row has a badge and little room, as on an iPad mini in portrait
  with the sidebar open: each adventure then takes two lines, as on an iPhone
- On an iPhone in the painted look, Date and Level above the list of adventures are one above the other, instead of
  breaking in the middle of the word
- On an iPhone, a note such as "(not counted yet)" in the list of adventures no longer breaks up the date and the kind
  of adventure. The track and XP go on a second line, with the note, where one line is too short
- What a scanned chronicle sheet gives no longer depends on the screen of your Mac: beside some
  screens, a clearly printed XP was missed and its field stayed empty
- Reading a scanned chronicle sheet finds its XP and gold again when the Mac, iPad or iPhone takes the X or P of
  "Total XP" for the same-looking letter of another alphabet
- A boon on a character's page no longer shows a count like "×4" that paizo.com gives for the whole account, so a
  wayfinder claimed for four characters doesn't look as if one character had it four times
- In the painted look with a light screen, the license texts in About on iPad and iPhone can be read: they were
  white on white
- An amount typed in Gold & Purchases without pressing Return is kept when you tap another character on the iPad,
  leave the app on iPad or iPhone, or quit it on the Mac
- On the Mac, in the painted look with a light screen, the Cancel button can be seen when you add a chronicle sheet
  or link a purchase to what allows it: it was white on white

[1.5.0]: https://github.com/scooper4711/chronicle-keeper/releases/tag/v1.5.0

## [1.4.0] - 2026-12-17

### Changed
- Painted and Flat are now under a Style submenu, in the View menu on the Mac and the Account menu on iPad and
  iPhone, as in the other Tableside Toolkit apps
- Your paizo.com account is in Settings on the Mac and under Accounts… in the Account menu on iPad and
  iPhone, where you can sign in, update your password and sign out, as in the other Tableside Toolkit apps
- When paizo.com stumbles, Chronicle Keeper tries again by itself, up to five times over 15 seconds, before
  it shows an error
- The status bar, and the sign-in screen, say when paizo.com is slow to answer or a call is being tried again,
  so the app never looks hung, and Chronicle Keeper gives up on an answer after 30 seconds instead of a minute

### Fixed
- An account with a thousand sessions or more refreshes again, instead of stopping with "Reading the Sessions
  tab stopped after 50 of 1 sessions", and a reputation or Fame of 1,000 or more shows
- A character sheet whose file name is very long, or ends in an odd way, stays the character's sheet when
  attached, instead of being lost along with the sheet it replaced
- Who Can Play…? says there are no adventures yet for an account without sessions, instead of "No Results"
  for a search nobody typed
- A price or an amount of gold too large to keep, such as a long run of digits pasted in or read off a sheet, is
  refused instead of closing the app or turning into a wrong amount, and in gold "5 cr" is no longer read as 5 gp
- When paizo.com sends a page Chronicle Keeper can't read, it suggests trying again in a few minutes, which nearly
  always works, and to look for an update only if it keeps happening, instead of announcing that Paizo's
  website has changed
- In the painted look, the level's ribbon hangs over the character card's frame instead of behind it

[1.4.0]: https://github.com/scooper4711/chronicle-keeper/releases/tag/v1.4.0

## [1.3.0] - 2026-12-11

### Added
- A progress bar while a refresh reads paizo.com, which moves forward as each page comes back
- Your Organized Play ID card, downloaded from paizo.com on each refresh and trimmed to the card. The toolbar's
  Show Your Organized Play ID button shows it, and so does the page with no character selected. Click or tap the
  card to copy your Organized Play ID
- A character's sheet can be a file as well as a link: a PDF, which opens in the app, or a Foundry export, which
  can be shared. Choose it or drop it on the Character Sheet row
- Adding a chronicle sheet of an adventure the character already has warns, naming the session that has it and its
  day, since a character earns each Chronicle once unless a Replay covers the session

### Changed
- More adventures show their cover: covers Paizo keeps at Amazon now load. Covers come only from Paizo's
  servers, so a cover kept on any other server, Warhorn's image host included, is left out
- Chronicle Keeper now waits half a second between its requests to paizo.com, to go easier on the site
- Boon PDFs download after a refresh instead of during it, with a count in the status bar, so a refresh ends as
  soon as your characters and sessions are read

### Fixed
- When paizo.com is down and sends an error page instead of its sign-in page, Chronicle Keeper says the site may
  be down and to try again later, instead of "Paizo's website has changed"
- A session paizo.com moves to another character takes its chronicle sheet, gold and correction along
- A session played before a level-up on the same day, but reported after it, no longer shows as played below its
  adventure's levels
- "Who can play…?" no longer offers a repeatable adventure to a character who already has it: Repeatable lets a
  player replay it with another character
- Reading paizo.com no longer stops with "Paizo's website has changed" for an account with a session whose points
  the app doesn't recognize

[1.3.0]: https://github.com/scooper4711/chronicle-keeper/releases/tag/v1.3.0

## [1.2.0] - 2026-12-08

### Added
- A painted look, parchment and wood for Pathfinder and starship metal for Starfinder. Style, in the Account menu on
  iPhone and iPad and in the View menu on the Mac, switches between Painted and Flat
- A gold and purchases ledger for each character, laid out as a spreadsheet, with amounts in gold pieces
- Ledger groups have titles, and a picked item's price can be overridden; a name nothing matches is a custom item
  with its own price
- Item prices from the pf2e data, for picking purchases
- The ORC License and Open Game License notices name every source book the item prices come from
- The demo characters have ledgers
- An adventure's kind and XP show under its title
- Each faction shows the status the character's reputation has earned (Liked, Admired, Revered, or the Starfinder
  tier), and how much the next one still needs
- A sparkle shows where a free Chronicle Boon or Game Reward is waiting to be claimed on paizo.com: beside the
  adventure, on the faction, in the sidebar and in a "Ready to Claim" list at the top of Boons
- A purchase marked as maybe not Society legal can be linked to the boon or the Chronicle Sheet that allows it,
  yours or another character's, which turns its warning into a green check
- A chronicle sheet is read when you attach or scan it: its XP, its gold or credits and the character number,
  on your device. One screen shows the page beside what was read, to check and correct before you keep it
- A sheet's XP counts for its session and its gold fills the ledger. Where the sheet and paizo.com's record
  disagree (another character, another adventure, other XP or gold), a warning says so, and you can clear it
- Items every Pathfinder has access to, such as wayfinders and the Pathfinder Society Guide's aeon stones, are no
  longer marked as maybe not Society legal
- Each purchase shows its item's level beside its name
- A second credit for an adventure the character already has, played or GM credit, is marked "Repeat" and gives no
  XP, gold or access, and its ledger group is locked, until you choose "Mark Replay Used"; then it counts normally
- Each adventure's gold and purchases fold away in the ledger, leaving a line with what it holds and the balance
- Drop a chronicle PDF on an adventure's row or its Chronicle Sheet section to attach it
- "Read Sheet…" in a sheet's menu reads one you attached earlier
- "Add Chronicle…" takes a chronicle sheet before paizo.com lists its session. It counts right away, for XP,
  level and gold, as a row marked "Unreported", and becomes the reported session when the GM reports it

### Changed
- Where a character's page is wide enough, as on an iPad in landscape or a wide Mac window, it has two columns:
  adventures beside gold, then boons beside notes
- A character's starting level and default track share a row where both fit, with the starting level first
- A long amount in the ledger shrinks to fit its column instead of being cut off
- Requires macOS 15, iPadOS 18 or iOS 18
- "Who Can Play…" has its own icon: a chronicle sheet under a magnifying glass

### Fixed
- Typed amounts are read with the device's decimal mark
- Items sold in batches are bought by the batch
- An item bought and sold together is listed in order
- A character whose ledger this version can't read is held back from syncing, with a prompt to update, and never
  overwrites the newer copy
- Settings that can't be read are never saved over
- At the largest text sizes, the bar at the foot of the window stays one or two lines instead of covering half
  the screen
- A chronicle sheet attached or a boon downloaded on another device shows without relaunching the app

[1.2.0]: https://github.com/scooper4711/chronicle-keeper/releases/tag/v1.2.0

## [1.1.0] - 2026-11-24

### Added
- Scan paper chronicle sheets with the document scanner
- Add portraits from Files, the clipboard and Demiplane

### Fixed
- Keep chronicle sheets when a character is renamed
- Keep track corrections when a character is renamed
- Recover settings iCloud rejected and give notes more room
- Build the Fame rosette from the artwork submodule

### Changed
- Pin the App Store tools to tabletop-kit 1.17.0
- Require tabletop-kit 1.17.0
- Specify scanning paper chronicle sheets
- Describe the new iCloud environment default
- Require tabletop-kit 1.16.0
- Update the Artwork submodule to 457740e
- Move BoonDownloads into its own file
- Add the shared App Store pipeline
- Require tabletop-kit 1.15.1
- Add the TestFlight targets
- Require tabletop-kit 1.14.0
- Add the App Store screenshot tour
- Require tabletop-kit 1.13.0

[1.1.0]: https://github.com/scooper4711/chronicle-keeper/releases/tag/v1.1.0

## [1.0.0] - 2026-11-21

### Added
- Initial release

[1.0.0]: https://github.com/scooper4711/chronicle-keeper/releases/tag/v1.0.0
