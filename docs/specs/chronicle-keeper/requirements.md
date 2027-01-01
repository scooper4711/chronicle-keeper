# Chronicle Keeper requirements

Chronicle Keeper reads a player's My Organized Play pages on paizo.com and keeps a local record of every character:
adventures played, faction reputation, XP and level.

## 1. Signing in and reading the account

- **R1.1** The app signs in with the email address and password the user gives it. They are kept in the Keychain and
  go only to paizo.com. The account is the "Paizo Organized Play" account of the suite's shared account settings
  (chronicle-keeper#160): Settings (⌘,) on the Mac, and "Accounts…" in the Account menu on iPad and iPhone, where
  the user signs in, changes the password and signs out; there Sign Out asks first, while the Account menu's Sign
  Out stays a shortcut that doesn't. Signed out, the window offers the same sign-in form and the demo account; the
  app never asks for a sign-in at launch. The demo shows as signed in as "the demo account", and signing out of it
  leaves the demo; its Update Password signs in to a real account, which also leaves it. New credentials are
  checked in a paizo.com session of their own, so a session already signed in can't make a wrong password look
  right, and a failed or canceled check changes nothing; once kept, the working session is dropped and signs in
  again with them. Signing out drops paizo.com's session too (chronicle-keeper#143). Signing in as another account
  forgets the first one's characters and reads the new one's.
- **R1.2** It reads the Summary tab (characters, campaign codes, faction reputation, Fame, Total Reputation) and
  the Sessions tab (every session, as player and as GM with credit applied to a character), following the page
  links until the range reaches the total.
- **R1.3** A GM-credit row is matched to a character by name and campaign. A row that matches no character is
  reported, never dropped.
- **R1.4** A crawl that ends early (a stale or missing next link, a total that doesn't add up) fails with an error
  that says what was being read, instead of returning a partial list. Pathfinder Adventure Card Society sessions
  (paizo.com draws them in 12 cells, without a Reputation column; their adventure's title names "PACS", "ACG" or
  "Adventure Card", is a bare code such as "4-6A: …", or starts "Curse of the Crimson Throne 1D: …") are not
  kept, but they count toward the total (#205). A row of another shape still makes the total come up short.
- **R1.5** Unknown campaign codes and adventure titles stay readable and are shown as they are.
  Starfinder Society's first season, which paizo.com titles in full ("Starfinder Society Scenario #1-10: …"), is
  shown from its code like every other adventure ("#1-10: …"); what is stored and matched keeps paizo.com's title
  (#201).
- **R1.6** A change on paizo.com is announced, never shown as a wrong password. Each failure has its own message:
  wrong password (with Paizo's own error text when it shows one), a refusal without a reason (names both causes),
  offline, no answer (a timeout, or a connection the site dropped, #259), paizo.com down (an HTTP 5xx, or a page with
  no password field where the sign-in page should be, as during an outage), and a changed site (captcha, a sign-in
  that leads nowhere, pages that can't be read, broken paging, 404 or 410). paizo.com often fails for a moment, so a
  page the app can't read says to try again in a few minutes first, and then, if it keeps happening, that the site may
  have changed and where to get an update.
- **R1.7** The Boons tab is read for each character's boons, and every boon PDF is downloaded once. A boon that
  can't be downloaded yet is shown as not available yet, not as an error. A boon that matches no character, or
  more than one, is reported.
  - The PDFs download after the refresh, which ends once the account and the card are read: a new user may have
    hundreds (chronicle-keeper#125). The status bar counts them ("Downloading boons: 12 of 100"). One run at a
    time: a refresh during it starts no second one, but the run looks again when it ends, for boons the refresh
    brought. A failure stops the run and shows in the status bar; signing out stops it and keeps nothing more.
- **R1.8** The user can attach their own chronicle sheet PDF to any session, or scan a paper one on the iPhone or
  iPad, replacing what was there before. Before a scan is saved, the user sees each page as it will be saved and
  can rotate, crop or rescan it, and then confirms the page and what was read from it on one screen (R1.11); the
  PDF shows each page the way up the user left it. Chronicle PDFs are never fetched from paizo.com: they are the
  user's own files, kept and synced the same way as boon PDFs (R4.2).
- **R1.9** The Boons tab's free reward lists are read too: Chronicle Boons and Game Rewards, for Pathfinder Society
  (second edition) and Starfinder Society (first edition). They are the same for every player and change rarely, so
  they are read once and then again only when the copy is older than 30 days, after a refresh and without holding it
  up. Opening a list is a request to read it, with no character chosen: nothing is bought, and R9.1 holds. A list
  that can't be read leaves the saved copy and shows no message.
- **R1.10** The app reads a chronicle sheet when it is attached or scanned: the adventure's number, the character
  number (the Organized Play number and the character's own part), the XP gained, the gold or credits gained and
  the event code. Reading happens on the device and nothing is sent anywhere. A sheet a program filled in is read
  from the PDF's own text; a scanned one by text recognition, handwriting included.
  - It never guesses. A value is read only when its label is on the sheet once, the sheet's format says where the
    label's box is, exactly one thing is written in that box, and that is a clean number. Anything less leaves the
    value unread.
  - An unread value changes nothing: XP, track and the ledger's gold are then exactly as without a sheet.
  - Paizo moved the reward boxes' labels over the years (under the box, over it, then under again), so the reader
    takes the format from the sheet's own labels. It is tested against every Pathfinder Society and Starfinder
    Society (second edition) chronicle. First edition sheets are best effort.
- **R1.11** One screen confirms the picture and what was read, with one button. It shows the page, which the user
  can zoom and rotate left or right, with the places the values were read from outlined, and editable fields for
  the character number, the XP and the gold or credits, filled with what was read. Text recognition misreads
  handwriting with full confidence, so nothing read is used before the user has seen it there. A value that
  disagrees with paizo.com's record or the ledger says so beside its field, so a misread is corrected before it
  becomes a warning (R1.12). A PDF goes through the same screen. A sheet attached before this version can be read
  later, from its menu, and one that was read can be checked and corrected again.
- **R1.12** A sheet and paizo.com's record can disagree: GMs make mistakes reporting and filling in sheets. The app
  then warns, in words, and the user can clear each warning once satisfied; nothing is blocked.
  - The sheet names another character than the session was reported for. Characters are compared by number, never
    by name, and by the character's own part of the number: every character of a player shares the Organized Play
    part.
  - The sheet is for another adventure than the session it is attached to.
  - The sheet's XP isn't what paizo.com's record gives (R2.11), or isn't XP the adventure can give.
  - The sheet's gold isn't what the user typed in the ledger (R5.11).
  - A cleared warning comes back when the sheet is read again with another value.
- **R1.13** On the Mac, and on an iPad with Files beside the app, a PDF dropped on a session's row or on its
  Chronicle Sheet section is attached to that session, through the same confirmation. One file at a time; a
  session that has a sheet asks before replacing it.
- **R1.14** A player gets the chronicle sheet at the table, often days before the GM reports the session. "Add
  Chronicle…" on a character takes a sheet whose session paizo.com doesn't list yet: scanned or attached, and
  confirmed on the same screen (R1.11), which then also asks for the scenario number and the day played. The sheet
  can't be kept without a scenario number, as that is what its session is found by (R1.15).
  - The sheet shows as a row of its own among the adventures and counts right away: its XP toward the level
    (what was read or typed; otherwise the normal XP for its kind of adventure), its gold in the ledger, and
    purchases can be placed after it. It counts as played in "Who can play...?" (R3.2), and is held or capped like
    any session (R2.6, R2.7).
  - It doesn't count for rewards to claim (R3.9): paizo.com hands none out for a session it doesn't have.
    Reputation and Fame stay as paizo.com reports them.
  - An unreported row never passes for a reported one. Its title is in another color; "Not reported yet" and the
    day it was added stand where "GM credit" goes; it has an "Unreported" badge, which says the same to VoiceOver
    and on a hover; the section's title counts such rows ("Adventures (12 · 2 not reported)"). The totals that
    include one say so: under the level in the character's header, as a badge beside the character in the
    sidebar, and in the ledger group's title. Its details say at the top that its XP and gold come from the
    chronicle sheet, and leave out what only paizo.com knows (Game Master, reputation, points, event).
  - The adventure is named by its number until its name is known: from another character's session of the same
    adventure, or looked up in the catalog (R3.8), which also gives its levels and cover.
  - The user can remove such a sheet at any time: some sessions are never reported, and a sheet can be added
    twice or to the wrong character. The app then asks whether to delete the chronicle or to attach it to another
    adventure, and offers for that only the character's reported adventures that have no chronicle sheet.
    Deleting removes the row, the PDF, what was read and its gold; purchases made after it stay, in the ledger's
    last group (R5.8), which the app says first. Attaching keeps everything, as in R1.15.
  - "Each character can only earn one copy of a Chronicle for any single adventure" (Guide to Organized Play,
    "Replaying Adventures → Rules for Replaying", PFS2 and SFS2), GM credit included (R2.12), and paizo.com doesn't
    enforce it. So a sheet of an adventure the character already has warns, under its scenario number, before it
    is kept and afterward on its row: it names the session that has it ("paizo.com already lists …" or "This
    character already has a chronicle sheet of …"), its day, and "GM credit" where it is one, and says a character
    earns a Chronicle once unless a Replay covers the session. Of two unreported sheets of one adventure, the one
    that counts later warns. Keeping it stays possible: the number may be misread, a Replay may cover it, or
    paizo.com may move the session to another character. A duplicate that arrives by sync warns the same way.
- **R1.15** When paizo.com lists the session, the sheet becomes that session's.
  - A character plays an adventure once for credit. So a sheet and a session of the same character with the same
    scenario number are the same session, whatever their dates, and a sheet never goes to a session with another
    scenario number. This holds when a refresh brings the session and when a sheet is added for an adventure
    paizo.com already lists. Four sheets from one convention day land on the right sessions whatever order the
    GMs report in. A session that has a chronicle sheet keeps it: a second sheet for it stays unreported, with a
    warning that paizo.com already lists the adventure.
  - The row then is the reported session, and everything the user kept for the sheet is the session's: what was
    read, its gold, the correction to its track or XP, the purchases bought and sold after it, and the links from
    purchases to it (R5.10), on every character. Gold the user typed for the reported session and a correction
    they made to it stay, and the sheet's warnings (R1.12) compare with them.
  - This is done at once, on whichever device reads the account first, and syncs (R4.2). The PDF follows on a
    device that has it: one that iCloud hasn't brought down yet still shows as the session's sheet and is moved
    when it has come. Nothing counts twice meanwhile.
  - A sheet with no session under its own character, whose scenario number and event code are those of a session
    of another of the user's characters in the same campaign, is not moved on its own. The app says so and offers
    to move the sheet to that character or to keep waiting for a corrected report. Moved, the sheet, what was
    read, its gold and its correction go to that character's session; the purchases made after it are the first
    character's own and stay in that ledger's last group.
- **R1.16** paizo.com corrects a session reported for the wrong character by moving it to the right one. What the
  user kept for the session follows it to one of their characters that now lists it: the chronicle sheet's PDF, what
  was read from it, its gold, its correction and its Replay, and purchases linked to its sheet point at it there.
  One player has one character in a session, so its event and session number alone say it is the same session
  (#55).
  - A session that already has a sheet on the new character keeps it, and the old one stays where it was.
  - Purchases bought or sold after the session stay in the old character's ledger, listed last (R5.8).
  - A session no character lists any more (stricken) keeps everything where it was.
  - Only a device that has just read paizo.com moves anything, as another device's list may be older; the PDF
    follows what was read from it, which syncs, so a device that hasn't refreshed never moves it back. A sheet
    with nothing read from it keeps its PDF where it was.
  - paizo.com writes a session number of 1,000 or more with commas ("1,234,567"), and it is read in full. Before
    #116 such a number read as 0, so what the user kept for that session is filed under the event and 0. It moves
    to the session's full number only when exactly one of the character's sessions in that event has such a number,
    the character lists no session at 0 any more, and nothing is kept under the full number yet. The sheet, what
    was read, its gold, its correction, its Replay, the purchases after it and those linked to it go along. In any
    other case nothing moves, and no session is moved between characters by an event and 0 (#116).
- **R1.17** Each refresh downloads the player's Organized Play ID card, the PDF behind the Summary tab's "Download
  Your … Card" button (its title is the player's role: Venture-Captain, or just Organized Play), and trims the page
  down to the card (chronicle-keeper#117). It does so even with a card saved, since titles change.
  - A toolbar button beside Refresh, "Show Your Organized Play ID", shows the card; it is disabled until a refresh
    has read one.
  - The page with no character selected shows the card above "No Character Selected" and its message.
  - Clicking or tapping the card copies the player's Organized Play number (its "ID #" line) and says so on the
    card for two seconds; VoiceOver announces it.
  - The card is site data: signing out forgets it. A card that can't be downloaded keeps the one read before.
  - Only the first refresh after signing in runs by itself; every other is the user's, so the card is fetched when
    there is none yet or when the user asks (chronicle-keeper#125).
- **R1.18** While a refresh reads paizo.com, the status bar shows a progress bar, which moves forward as each answer
  comes back (chronicle-keeper#125). The requests expected grow as the reader learns of them (a further page of
  sessions, a sign-in, the card), so the bar can step back a little when it does. Boon PDFs aren't in it: they have
  their own count after the refresh (R1.7). The demo shows a spinner. While the calls wait on paizo.com, the bar's
  words say so, during a refresh and during boon downloads, and so does the sign-in form's footnote, so a slow
  site doesn't look like a hung app (chronicle-keeper#158): "paizo.com stumbled. Trying again in N seconds (k of
  5)…" while a step waits to be retried (R9.8), then "Trying again (k of 5)…" while it is, and "Waiting for paizo.com, which is slow to answer…" once an answer has taken 5 seconds.

## 2. Progress

- **R2.1** Each session's track is decided in this order: the user's override, the track its reputation implies
  (half the normal value for its kind is slow, the full value is normal), the character's default track. The
  result carries its source so the interface can show why.
- **R2.2** XP is the sum of each session's XP; level is the starting level plus XP divided by the campaign's XP per
  level, capped at the campaign's maximum level. Characters begin play at 0 XP.
- **R2.3** Starting level is chosen per character: 1st, 3rd, 5th or 7th in second edition, 1st in first edition.
- **R2.4** Faction reputation, Fame and Total Reputation are shown as Paizo reports them. Starfinder Society second
  edition shows no factions.
- **R2.5** Slow track in Starfinder Society (second edition) counts from 30 July 2026; earlier sessions are normal.
- **R2.6** A session played *below* its adventure's own level range is a held Chronicle: it doesn't bank its XP
  where it was played. Instead it is queued, in the order played, until the character's level reaches that
  range, then applied as a batch, in the order the held sessions were earned (Guide to Organized Play, "Applying
  Credit": "Normally, Chronicles are applied as soon as they are issued" — held ones are the exception). A
  session played within or above its range is never held: it applies immediately, in full, in play order. The player
  can let a held one count when it was played (R2.13).
  - An adventure's levels come from paizo.com's description of it, and where that gives none, from the table of
    published adventures the app ships with (Stephen, 2026-12-24, #202). A number counts only within its campaign, and
    an adventure without one is found only by its whole name. Where neither knows, as for an adventure newer than the
    app, a numbered one has the levels Warhorn gives it (R3.8). Else the levels are unknown, and the session is never
    held for them.
  - Levels from Warhorn count only by the adventure's number, never by its name, and only from 1 to 20. Where Warhorn
    has one number under two titles with different levels, it gives none. The app names Warhorn as their source on the
    session's page, that of a sheet added ahead of its report too (R1.14): "Scenario · Levels 3–6, from Warhorn", and where the page says why a Chronicle is held or flagged
    (R2.13).
  - Such levels can arrive some seconds after the session itself, when Warhorn has answered. The notice of R2.14 doesn't
    come for them again. Until each device has asked Warhorn, two devices can show another level for a character.
  - paizo.com gives no time of day, and lists one day's sessions in the order the GMs reported them. So within a
    day, sessions of adventures for lower levels count first, and paizo.com's order decides the rest. A level only
    rises during a day, so no order holds back fewer sessions: one played in range before a level-up at a
    convention isn't shown as held because it was reported after (#54). A day's held sessions apply in that order
    too, so of a batch the lower adventure's cap (R2.7) is met first. A Chronicle number the player typed beats both
    within the day (R2.15).
- **R2.7** A held session, once applied, is capped so it can't carry the character's level past that specific
  adventure's own highest level: "a character's level cannot exceed the level of any Chronicle applied to them,
  [so] any out-of-level Chronicles applied are lost." The lost portion, if any, is shown. A held session the
  character never catches up to (nothing afterward reaches its range) is never applied at all.
- **R2.8** Each session shows the level the character was at walking in, when its credit lands (not the level it
  leaves them at), marked when that session was held (R2.6), and sorts by when its credit was actually banked
  (`applyOrder`), not necessarily by when it was played.
- **R2.9** paizo.com leaves the date off some sessions reported at a convention. Such a session counts as played on
  the last day of its event, as a convention's Chronicles apply when it ends: the latest date of the account's
  sessions with the same event code, any character's, when those dates fall within a week of each other. It sorts
  after the sessions really played that day, and the date is marked as worked out wherever it shows, with the
  reason. An event code in use for longer than a week (a store's or lodge's regular games) dates nothing, nor does
  an empty one, and such a session stays undated and counts as the oldest.
- **R2.10** Each faction's reputation shows the status the Guide gives it, under the faction's name: in Pathfinder
  Society (second edition) Ignored from 0, Liked from 20, Admired from 60 and Revered from 120; in Starfinder
  Society (first edition) Tier 0 to Tier 4, from 0, 5, 15, 25 and 45. Its explanation says how much reputation the
  next status still needs. Campaigns without such a ladder, and Fame and Total Reputation, show none.
- **R2.10a** The reputation folds away under its title, as the other sections of a character's page do. Folded,
  it leaves one line with each faction by the code paizo.com's session reporting form gives it, and its reputation,
  then Fame, Total Reputation or Prestige by name: "EA 12 · GA 4 · Fame 56". The codes: Pathfinder Society second
  edition EA, GA, HH, RO, VS, VW; first edition TC, DA, EX, GL, LE, SS, SiC, SOV, and SZ, SL, LL for the retired
  Sczarni, Shadow Lodge and Lantern Lodge; Starfinder Society ACQ, ADV, COG, DAT, EXO, MH, WAY, and one per Second
  Seekers leader: SS-E, SS-JA, SS-LE, SS(R), SS-SAR. VoiceOver reads the names in full. Whether it is folded is kept
  for every character and across launches.
- **R2.11** A chronicle sheet's XP (R1.10) counts for its session, ahead of what paizo.com's record implies and
  behind the user's own override, wherever it is XP the adventure can give: its normal XP, or half of that where
  slow track is allowed. Half means slow track, the full amount normal. XP the adventure can't give isn't counted
  and is reported (R1.12). The session says that its track and XP come from the Chronicle Sheet.
- **R2.12** "Each character can only earn one copy of a Chronicle for any single adventure" (Guide to Organized
  Play, "Replaying Adventures", in both second edition guides), GM credit included. paizo.com accepts a second copy
  anyway, so the app works it out:
  - Of a character's sessions of one adventure, played or GM credit, reported or unreported (R1.14), the one that
    counts as played first (R2.9) counts. Each later one is a repeat. A dated session comes ahead of an undated
    one, which sorts as the oldest only for want of a date.
  - Every kind of adventure is held to it: intros and bounties too. The Repeatable tag, which they have always had,
    lets a player replay an adventure with another character; since 30 July 2026 every adventure can be replayed
    that way.
  - One adventure is matched as "Who can play…?" matches it: the same code ("6-08", "Quest 19", "Bounty 4"), or,
    where either has no code, the same words of its name. The product alone doesn't decide: one product can hold
    several adventures, each with its own Chronicle, as the Beginner Box's Upper and Lower Dungeon do. Other
    characters' sessions never count against this one.
  - **A Replay** (40 Achievement Points) lets the character earn the adventure's rewards normally, once: one
    Replay covers one session, so three credits for one adventure need two. paizo.com shows Replays only as a count
    in the point totals, so the user says which repeat a Replay covers ("Mark Replay Used" in its details), and can
    take it off again ("Remove Replay"). This is the user's data, kept with the ledger (R5.9), synced, and moved
    with an unreported sheet to its session (R1.15).
  - A repeat a Replay covers counts in full and is marked "Replay" with a badge and "Replay of <day>" under its
    title. Its symbol is a checkmark: a circular arrow there reads as a button that undoes the Replay.
  - A repeat no Replay covers is a warning (orange), and gives no credit until a Replay covers it or Paizo moves it
    to another character or strikes it: no XP (R2.2), gold or access (R5.12), and it counts toward no reward
    (R3.9). Faction reputation and Fame are paizo.com's own totals (R2.4), so they include it regardless.
  - Its XP shows as not counted. Its row says "Repeat" with a badge and "Already played <day> · needs a Replay"
    under its title, after "GM credit" where it is one. Its details say "This character has already played this
    adventure, on <day>. It counts only if you used a Replay (40 Achievement Points) on this session. Otherwise
    contact Paizo to have it moved to another character or stricken from this one.", then what it doesn't count
    for. An unreported sheet of an adventure the character already has is a repeat too. Color is never the only
    signal.
- **R2.13** A second-edition session (Pathfinder or Starfinder) can be marked on its page as played with a pregen,
  and at which level: only the adventure's levels are offered (Stephen, 2026-12-21, #175), and of those only
  1, 3 and 5: "Pregens are only 1/3/5" (Stephen, 2026-12-24). Where none is left to offer, the page has no Played As.
  Another level marked before then still counts, and stays in the menu until the player picks a different one, so that
  no character changes by itself. For an adventure whose levels aren't known (R2.6), all three are offered (#265); a
  marked session
  then waits for the pregen's level alone, and loses no XP to a highest level. The Guides (Pathfinder Society and Starfinder Society, second edition, "Applying Credit") say:
  > Chronicles earned by playing a pregenerated character can be assigned in one of the following ways:
  > - Assign to a 1st level character: Apply the Chronicle immediately. Award gold as if the earning character is
  >   at 1st level. If the character is below the lowest level that can play the adventure, they do not benefit
  >   from any Boons or item unlocks on the Chronicle until they reach the lowest level allowed to play the
  >   adventure.
  > - Assign to a new character at the same level as the pregen: Apply the Chronicle immediately.
  > - Assign to a character at a lower level than the pregen: Hold the Chronicle and do not apply it immediately.
  >   Once the character reaches the pregen's level, you must apply the Chronicle immediately (see details below).

  The details below are those of every held Chronicle (R2.6): applied in the order played once the character
  reaches the level, one at a time, and a character's level can't pass any Chronicle's own highest level. They say
  nothing of gold. So a marked session is held until the character reaches the higher of the pregen's level and
  the adventure's lowest, unless the character is at 1st level, when it applies at once; its gold hint (R5.2) is
  for 1st level then, and otherwise for the pregen's level. The app doesn't track Boons or item unlocks, so the
  rest of the first case is the player's to follow. The Guide lets a 1st-level character's player choose any of
  the three ways; the app applies at once there unless the player holds it (below). A Chronicle still waiting says which
  level it waits for, and its XP counts as not counted yet, not as lost. GM credit gets no mark: it isn't earned
  by playing a pregen, or anything (its timing is below). A stored level outside the adventure's
  range counts as no mark. First-edition
  characters get no mark: only the second-edition Guides were read for it. The mark is kept with the ledger
  (`CharacterWealth.pregenLevels`), which older versions leave whole, and moves with the session's other data.

  **Applying at once or holding** (Stephen, 2026-12-22, #221: "Offer a choice", for GM credit and pregens alike).
  The Guides' "GM Chronicles" (both second editions) say: "When a Chronicle is assigned to a character who is below
  the lowest level allowed to play the adventure, treat it as if the GM had played a pregenerated character at the
  lowest level allowed to play the adventure." So GM credit given below the range falls under the first case
  above as well. Where a credit reaches a character at 1st level below the level it would wait for, the session's
  page offers both: apply it now, or hold it until that level. That includes a pregen above 1st level in an
  adventure that starts at 1st level, or whose levels aren't known (#265). A pregen's applies now unless the player
  holds it (as before); GM credit is held unless the player applies it now (as before), so nothing recorded
  changes until the player picks. The choice is kept with the ledger (`CharacterWealth.creditTimings`, a
  `CreditTiming` per session as text), merges per session, moves with the session's other data, and stays in the
  file even when it equals the default. A value this version doesn't know (a later one's) counts as no choice and
  is kept. A stored choice on a session that doesn't qualify counts as none and stays in the file, so it holds
  again if the session qualifies again.
  What applying now changes, besides the XP counting at once (which can bring the character to a level that
  releases other held Chronicles sooner, R2.6):
  - Gold: "Award gold as if the earning character is at 1st level" ("credits" in Starfinder): the gold hint is for
    1st level (R5.2). Held, GM credit's hint is for the level it applies at ("A GM's character receives credit for
    the level range they are in when the Chronicle is applied"), and a pregen's for the pregen's level.
  - Downtime and Earned Income: "When a Chronicle is applied, the following things happen in order: earn adventure
    gold, complete Downtime, then earn XP." Applied now, its Downtime is at 1st level. The app's income field takes
    what the player typed (R5.14), so this is the player's to follow.
  - Items and Boons: "they do not benefit from any Boons or item unlocks on the Chronicle until they reach the
    lowest level allowed to play the adventure." The app doesn't track those, so this is the player's too.

  **Counting a held session when it was played** (Stephen, 2026-12-24, #202: "Yes, but flag it in text"). The level a
  session was played at is the app's reckoning, and wrong when a Chronicle is missing or a track is off. So the page
  of every session that is or was held offers Applies too, in every campaign: "Hold Until Level 3", as the Guide says
  and as it stays until the player picks, or "When Played". Then it applies in full where it was played, at the level
  reckoned there, and the app says so in words for as long as that level is below the one it would wait for: on its
  page, "Counted at level 2, below this adventure's levels (3–4)." ("(3–6, from Warhorn)" for Warhorn's) or "Counted at level 3, below the pregen's level
  (5).", and in the character's list, "4 XP (counted at level 2)". Nothing else is flagged. The flag follows the
  reckoning, not the stored choice: it goes when the level comes into range, and comes back when it falls out of it.
  The gold hint is for the character's level then, a pregen's too: the one case where the Guides apply a credit early
  awards gold for the earning character's level.

  What each stored `CreditTiming` does, by where the credit reaches the character:

  | Stored | Pregen's Chronicle or GM credit, at 1st level below the range | Any other, below the level it waits for | In range |
  | --- | --- | --- | --- |
  | none, or a later version's value | pregen: applies at once; GM credit: waits | waits | applies |
  | `atOnce` | applies at once | waits | applies |
  | `held` | waits | waits | applies |
  | `whenPlayed` | applies at once, not flagged: the Guides allow it | counts, flagged | applies |

  `atOnce` was only ever offered at 1st level, so it never turns into the player's word against the Guide's rule. A
  device on a version that doesn't know `whenPlayed` keeps the value and goes on holding the session, so it can show
  another level for the same character until it is updated.
- **R2.14** When the app learns the levels of adventures paizo.com gives none for (#202), sessions of them can count
  differently. The app says so once on each device, in a sheet that only lists: each character whose sessions
  changed, with "now level 2 instead of 3" or "now 4 XP less", and each session, which opens its page inside
  the sheet: going back returns to the list, brought up to date, until the player is done. A session is
  listed when its XP waits now, when it loses XP to the adventure's highest level, when more of it counts, or when its
  pregen mark is outside the levels now known and so does nothing.
  - It comes once the account and the player's own data are there, after the other devices' changes or 30 seconds,
    and never over another sheet or alert. It counts as seen when it is on the screen.
  - A session the player lets count when played isn't listed, nor one that was held and has applied since.
  - It names Played As only where a listed session's page has it: not for GM credit, nor where no pregen fits (R2.13).
  - A new install gets none, nor does someone who was signed out at launch, whose saved account is gone, nor the
    demo account, except for its UI test (`-showsLevelNotice`).
- **R2.15** Every Chronicle of a character has a number (#308). The app counts them oldest first, played and GM
  sessions together; a repeat without a Replay (R2.12) earned no Chronicle and has none. On the session's page the
  player can type the number on their Chronicle, from 1 to 999: it stands as typed, also for a repeat, and the count
  goes on from the highest number so far, leaving out every typed one. Emptying the field goes back to counting.
  - Typed numbers decide which of one day's sessions counts first, ahead of the adventures' levels and paizo.com's
    order (R2.6). They never beat a date, also one worked out from the event's last day. A session without a typed number keeps its place, and equal numbers keep
    the order the app gives. Where only the numbers put a session behind another, its page says so.
  - Two Chronicles can have one number: both keep it, and each page names the other.
  - The adventures table has a column for it. Where there is no room for columns, the line under the title starts
    with it: "Chronicle 7 · GM credit".

## 3. Using the record

- **R3.1** Level and XP show in every overview.
- **R3.2** "Who can play...?" lists the characters in an adventure's campaign who haven't played it and whose level
  is in its range, with the rest shown dimmed and the reason. A character who has an adventure has played it, GM
  credit included, even when it is tagged Repeatable: that tag lets the player replay it with another character
  (R2.12). A chronicle sheet added ahead of its report counts as played (R1.14). The adventures are listed by campaign,
  then by the title shown (#201), numbers in order. A campaign's code before the number ("SFS2 #1-15") doesn't count.
- **R3.3** Each character has notes, a portrait and a character sheet. Chronicle Keeper is the record: it never takes
  its data from the sheet.
  - The sheet is one **Character Sheet** row that holds a link or a file, whichever was given last (#82). Empty, it
    takes a pasted link ("Pathbuilder or Demiplane link") or **Choose File…**: a PDF, or a Foundry export in JSON.
    A link or a file can be dropped on it.
  - A link shows its site's name, **Open**, and a ⋯ menu (Edit Link, Choose File Instead…, Remove). A file shows its
    name, kind and the day it was added, since a file is a snapshot; **Open** shows a PDF in the app's viewer, and
    a Foundry export, which nothing on an iPhone can usefully show, has **Share** instead. Its ⋯ menu has
    Replace…, Share and Remove…. Replacing or removing a file asks first. The header's button does the same as
    the row's.
  - The file is kept in iCloud Drive beside the chronicle sheets (`<character number>/Character Sheet/<its
    name>`), and the file itself is the record: nothing about it is in the character's settings, so a device on
    an older version, which saves those without knowing of it, can't erase it. Existing links stay as they are,
    and the Demiplane portrait keeps working.
- **R3.4** Boon PDFs can be opened, shared and printed. A boon shows no count from the Boons tab's Quantity
  column, which paizo.com gives for the whole account (each character's row of a boon bought for four characters
  says 4); a boon a character holds twice is two rows.
- **R3.5** A demo account with fictional data runs without a Paizo account or the network. It doesn't offer a
  portrait from Demiplane.
- **R3.6** An adventure in a character's table opens that session's details, laid out like a message: the
  adventure, the Game Master, the character and the date at its head; then everything the row abbreviates spelled
  out (kind and levels, the level it was credited at, track, XP awarded and lost, progress into the level,
  reputation, points, event, paizo.com's notes), each with its explanation where the table has only a mark; then
  the session's chronicle sheet (R1.8), its pages shown in place, to open, share, remove or attach.

- **R3.7** "Who can play...?" offers every adventure Paizo has published for the Pathfinder and Starfinder Society
  campaigns the player has characters in (scenarios, specials, intros, quests, bounties, and the sanctioned
  adventures and Adventure Paths), not only the adventures in their own sessions. It searches Warhorn's catalog
  (warhorn.net) by code or title as the user types, so a new scenario shows as soon as Warhorn lists it, and can
  be narrowed to one campaign. Warhorn's other games and the entries events make for themselves are left out.
  Each adventure has its cover, its levels, and whether it is tagged Repeatable (R3.2). Before anything is
  typed, offline, and when Warhorn can't be reached, the adventures in the player's own sessions are listed, and
  the app says which it is showing. The demo searches a few made-up adventures of its own (R3.5).
- **R3.8** A session's details show its adventure's cover, whole and with square corners, as Paizo's Community
  Use Policy asks: never cropped or rounded, here or in "Who can play...?". The covers of the numbered adventures in the player's
  sessions are looked up in Warhorn's catalog, by number, after the account is read, and saved with it, so
  showing one asks nobody; a later refresh looks up only the adventures that are new or had no cover. The same answer
  gives the levels of an adventure that neither paizo.com's description nor the app's own table has them for (R2.6).
  Such an adventure is looked up at every launch and refresh, so that a correction at Warhorn arrives, until a version of the app
  ships with its levels. An answer without levels leaves the ones it had. An
  adventure without a number (a standalone adventure, an Adventure Path volume, an intro) gets its cover from a
  table the app ships with, and is never asked for. A catalog that can't be reached leaves the account as it is,
  without a message. Warhorn is sent the text typed into "Who can play...?" and the numbers of the adventures in
  the sessions and in the chronicle sheets added ahead of their report (R1.14), and nothing else from the account:
  no title, email address, player number, character or date, and never the event a session was played at. Like
  every website, Warhorn sees the device's internet address, so the privacy policy promises only what is left out
  (chronicle-keeper#105).
- **R3.9** The app signals each free reward a character may claim on paizo.com and hasn't yet.
  - A Chronicle Boon is one when the character has a session of the adventure it names (as player or as Game
    Master with credit), by its number or else by its title. A Game Reward is one when the character has the
    reputation it asks for (a status such as Liked, R2.10, or a number) with the named faction or with any faction,
    has played the number of sessions it asks for, or has played the adventures it names (one of them for "OR",
    each of them for "AND").
  - A reward the character already has, by the name the Boons tab lists, is never signaled. Nor is one for a
    session paizo.com doesn't list yet (R1.14).
  - An adventure's "Boon A", "Boon B" and "Boon C" are alternatives: the Chronicle Sheet says which one was earned.
    A character who has one of them isn't eligible for the others, so nothing is signaled; a character who has
    none gets one signal that names the choices.
  - A condition the app can't check from the account (every part of a series, a compilation, a Chronicle Sheet
    count) is never signaled, nor is a reward for a character whose name another character shares, as the Boons
    tab names only the character. A missed reward is better than a false one.
  - Known limit: each character is checked on its own. A boon worded for the whole account ("One of your
    characters…", "Your characters…") is signaled for every character with a session of its adventure until that
    character has it, even after another character claimed it.
  - The signal is a sparkle, moving unless the device reduces motion: beside the adventure in the character's
    table and in the session's details, on the faction's tile, on the Boons section's title and beside the
    character in the sidebar. It says which reward and why, and opens a list with a button to the Boons tab on
    paizo.com, where the user claims it. "Ready to Claim" at the top of the Boons section lists them all. After
    the next refresh a claimed reward is among the character's boons and its signal is gone.
- **R3.10** The character list can be sorted and filtered from a menu in its toolbar, and searched (#176). On the
  iPad the menu is in the sidebar bar's "⋯", so Who Can Play… keeps the one place beside the Account menu.
  - Sort: by character number (paizo.com's order, the default), name, level (highest first) or last played (the
    most recent session first, Game Master credit included; a character who never played last). Ties go by
    character number. Each game's section is sorted on its own, and the games keep their order.
  - Filter: show or hide each game, and keep a range of levels (from and to, 1 to 20, each end Any for an open
    end, so "From 5" alone is 5 and up). Choosing an end past the other pulls the other along: From 15 with To 10
    is 15 to 15. The menu's icon is filled, and VoiceOver says "Filtered", while either narrows the list, and
    "Show All Characters" undoes both. While it is narrowed the list also ends with "Some characters are hidden."
    and "Show All Characters", as on the iPad the icon is in the bar's "⋯".
  - The search field matches the name, ignoring case and accents, or the character number.
  - A game left without characters has no section. When nothing is left, the list says so and offers "Show All
    Characters", which also clears the search.
  - The sort and the filters are kept on the device across launches; the search is not.
- **R3.11** The titles of a character's Adventures and Boons sections have "Show in Finder" on the Mac and "Show in
  Files" on iPad and iPhone (#177), which open the folder of that character's chronicle sheets or boons, or the
  library's own folder while the character has none. The button isn't there before either folder exists, nor on
  iPad and iPhone in a build that keeps the files on the device only, as the Files app doesn't show that folder.
- **R3.12** On the Mac, "Who can play...?" is a window of its own, which the player can move, resize and keep open
  beside a character (#305). A character picked there shows in the main window used last, which comes forward; with no
  main window open, one opens. The window stays open after a pick, never opens by itself at launch, and with nobody
  signed in says to sign in. On the iPad it is a sheet as large as a page.

## 4. Data

- **R4.1** A refresh replaces the site's data and never touches the user's own data (overrides, default track,
  starting level, notes, links, portraits), with one exception: what the user kept for a chronicle sheet added
  ahead of its report is filed under the session when a refresh brings it (R1.15). Nothing of it is changed or
  lost.
- **R4.2** The user's own data syncs between their devices through iCloud when the build has iCloud turned on, with
  edits on two devices both surviving. Site data doesn't sync.
  - When the user deletes the app's data in iCloud's storage settings, it stays deleted (#300): each device keeps its
    own copy and sends nothing, also after the app is started again. An alert says so once, and Accounts says it until
    the user turns syncing back on there, which uploads everything. A zone that is gone for another reason is made again.
  - A device on 1.5.0 or earlier doesn't know the pause, and uploads its own copy at its next launch.

## 5. Gold and purchases

The Guide asks that "all purchases must be recorded on a Chronicle Sheet or on a separate record tracker". Each
Pathfinder Society and Starfinder Society (second edition) character has such a ledger; first edition campaigns
have none.

- **R5.1** The ledger starts with the starting gold (or credits) for the character's starting level: 15, 75, 270 or
  720 gp in Pathfinder Society, 150, 750, 2,700 or 7,200 credits in Starfinder Society (the lump-sum option). The
  user can change it.
- **R5.2** Each adventure has one field for the gold or credits it gave, typed from the chronicle (Earn Income
  included) or filled from it (R5.11). No formula feeds the balance: an empty field counts as nothing, and the
  ledger says how many adventures have none entered. As a placeholder only, the field shows the
  10-Treasure-Bundle amount at the level the character played it at (Pathfinder) or the Credits Awarded at that
  level (Starfinder); for a session played with a pregen, at the pregen's level, or at 1st level when its Chronicle
  went at once to a 1st-level character (R2.13).
- **R5.3** A purchase records the item (from the item data, or typed by hand), its level, rarity, unit price and
  quantity, and the adventure it was bought after (or starting gold). Name, level, rarity and price are copied
  into the purchase, so it reads the same without the item data. The ledger shows the item's level in smaller
  secondary text beside its name, on the same line, so the rows don't grow. At the accessibility text sizes the
  form that adds or edits a purchase puts its fields and buttons one under the other, so all of them stay on an
  iPhone's screen (#229).
- **R5.4** A purchase can be sold, for half the price paid, after any adventure from the one it was bought after
  on. The sale is its own line under that adventure.
- **R5.5** A purchase or sale can be moved to after any other adventure. A purchase moved past its sale takes the
  sale along; a sale is never placed before its purchase.
- **R5.6** The balance runs oldest first, in the order credit was banked (R2.8): starting gold, then for each
  adventure its gold, its purchases and its sales. A negative balance is shown in red with a note; nothing is
  blocked.
- **R5.7** A purchase is marked, with the reason in words, when its item level is above the character's level at
  that point (minimum 2) or its rarity isn't common. Moving the purchase re-checks it. Linking it clears the
  marks (R5.10).
  - In Pathfinder Society (second edition), an uncommon or rare item every character has Access to isn't marked
    for its rarity: one whose printed Access is membership in the Pathfinder Society (most of *Lost Omens:
    Pathfinder Society Guide*'s gear, the *Character Guide*'s Pathfinder Society items, GM Core's wayfinder), or one
    Paizo's Character Options page opens to all characters (the wayfinder, the archaic wayfinder, the everyneed
    pack, scholarly journals and survey maps, the staff of the unblinking eye, the prankster's perpetual pieplate).
  - Not one of *Limited* availability, which needs a boon however common (the Chronicler, Razmiri and Rescue
    wayfinders, faction gear), nor Access tied to a lodge, a faction or a region. Aeon stones only as the
    Pathfinder Society Guide prints them; the Core Rulebook's and GM Core's need Access.
  - An item from the item data is known by its ID, one typed by hand by its name. The list (`SocietyAccess`) was
    taken on 2026-11-29 from Archives of Nethys' Access lines and the Character Options page of 4 November 2026.
- **R5.8** Purchases tied to a session paizo.com no longer lists, or to a chronicle sheet the user deleted (R1.14),
  are kept and shown in a last group, never dropped.
- **R5.9** The ledger is the user's own data (R4.1, R4.2): a refresh never touches it, and it syncs. A device on an
  older version that saves the character's other settings never erases it.
- **R5.10** The user can link a marked purchase to what makes it legal: a boon, or a Chronicle Sheet (a session).
  - The app doesn't check that the boon or the Chronicle Sheet grants the item: the user vouches for it. Either
    kind of link clears every mark, the level one too.
  - A linked purchase shows a green check in place of the warning, and its name in the normal color. The check
    says what the link waives, which boon or Chronicle Sheet it is and whose: "Uncommon: Access from Korbul
    Thornbrook's boon Abendego's Cannon." Unlinking brings the marks back.
  - The boons and Chronicle Sheets offered are those of the characters in the same campaign (the same game and
    edition), the buyer's own first. A boon may belong to another character: one worded "One of your characters
    gains access…" is claimed by one character and used by another. A boon whose character the app can't tell
    (R3.9) isn't offered.
  - A boon is linked to at most one purchase, across all characters. Choosing one that is linked already moves
    the link, after saying what it is linked to now. A Chronicle Sheet usually lists several items, so it may be
    linked to any number of purchases.
  - Selling the purchase doesn't free the boon: the link stays with the purchase. Removing the purchase does.
  - The Boons section shows the purchase a boon is used for, and whose.
  - The link is part of the ledger (R5.9). Two devices can each link one boon before they sync: both purchases
    then keep their link, and both say that the boon is linked twice, for the user to settle.
- **R5.11** A chronicle sheet's gold or credits (R1.10) fill the adventure's field in the ledger when that field
  is empty, and never replace what the user typed. An amount the sheet filled in is marked as the sheet's, and
  follows the sheet when its reading is corrected. Where the sheet and a typed amount differ the app says so
  (R1.12) and offers to take the sheet's amount. Only the first sheet format has an Earn Income box, which is added
  to the gold; on later sheets the GM may have left Earn Income out, which is for the user to see in the
  confirmation (R1.11).
- **R5.13** Each group of the ledger (starting gold, each adventure, the unlisted group) folds away on its own
  from its title, as the section does. A folded group keeps its title and says what it holds and the balance after
  it ("2 purchases, 1 sale · 120 gp"). Whether a group is folded is kept per character and group, across launches,
  on the device only. Dropping a purchase or sale on a folded group still moves it there.
- **R5.14** Each adventure that counts has an "Income earned" line under its gold, with one field for income earned
  after the session and not on its chronicle sheet (Earn Income in downtime; Stephen, 2026-12-21, #174). The sheet's
  own Earn Income box stays part of the gold (R5.2). An empty field counts as nothing and isn't counted as missing;
  what is typed is kept as it is, unchecked against the Earn Income table. A repeat no Replay covers has none (R5.12).
- **R5.15** Under each adventure, next to Add Purchase, a Sell Inventory button lists what was bought before that
  adventure and isn't sold yet, each with its sale value (R5.4). The player ticks what to sell, sees the total, and
  sells it all after that adventure in one go (Stephen, 2026-12-22, #212). A purchase sells whole, as with R5.4. The
  button shows only where there is something to sell, and not under a locked adventure. Nothing bought after a
  locked adventure is listed (R5.12). Something sold by the time the player sells (on another device, while the
  list was open) stays where it was sold.
- **R5.16** Under an adventure's title the ledger says in words which level is meant (#307): "Played at level 3", and
  "Played at level 3, reached level 4" when the character gained one. The level reached is the one purchases are
  checked against (R5.7). A held Chronicle adds the level it was credited at, or waits for: "Played at level 1,
  credited at level 3". A pregen's names the pregen's level, "Played as a level 3 pregen, credited at level 1", and GM
  credit, which nobody played the character for, says only "Credited at level 3". A repeat that doesn't count (R5.12)
  was credited nowhere: it says only how it was played, and GM credit says nothing.
- **R5.12** A repeat no Replay covers (R2.12) gives nothing to the ledger, and its group is locked:
  - The group is grayed out. Its gold field stays, read-only, so what the user typed or the sheet filled in isn't
    lost, but the amount doesn't count toward the balance, says so, and doesn't count as missing (R5.2).
  - Nothing can be added to it: no Add Purchase, and it is offered neither as a place to move or sell a purchase
    nor as a drop target (R5.5).
  - Purchases already in it can still be moved out or removed; nothing else (edit, sell, link) is offered for them.
  - Its Chronicle Sheet isn't offered as a link (R5.10). A purchase linked to it already is marked again, as if
    unlinked, and says that the sheet is a repeat without a Replay that gives no access, so the user can link the
    first copy.
  - Once a Replay covers it, the group is an ordinary one again.

## 9. Conduct

- **R9.1** The app only reads the signed-in user's own account.
- **R9.4** Every request identifies the app, with the suite's User-Agent and nothing else:
  `ChronicleKeeper/<version> (Tableside Toolkit; +https://www.tablesidetoolkit.com)`, so Paizo can tell the traffic
  apart and block it if it has to. It doesn't pose as a browser (#203). No email address goes in the header.
- **R9.5** The repository holds no real account data; fixtures are sanitized.
- **R9.7** Requests to paizo.com go one at a time, each at least half a second after the last answer
  (chronicle-keeper#125). Its Organized Play pages run on an old server, and a refresh, or a new user's first with
  every boon to download, is many requests in a row. A request canceled before its turn is never sent, and a
  refresh or sign-in stopped that way shows no error.
- **R9.8** A step that reads paizo.com (a tab read and parsed, the whole Sessions crawl, a PDF, a reward list, the
  sign-in) is tried again when it fails in a way that passes: a dropped or slow connection, an HTTP 5xx, an outage
  page, or a page that can't be read. At most 5 retries, after 1, 2, 3, 4 and 5 seconds (chronicle-keeper#156, the
  suite's rule for paizo.com). A request times out after 30 seconds without an answer (#158). A refused email address and password, a sign-in that changed (a captcha, a form
  leading elsewhere, a page that may say the account is locked), missing credentials and being offline are never
  retried, nor is any step that could have saved something on paizo.com (the app has none).
  - A password paizo.com answered is never sent again because a later request failed: the sign-in's requests are
    retried one by one, and when the page that shows whether it was accepted can't be read, the step ends (#196).
    When its answer gets lost, paizo.com may have refused it already. So a typed password is sent once for each press
    of Sign In, and the stored one at most once more by itself, which then ends its step (#256, R9.9).
  - A refresh that couldn't read the account asks paizo.com for nothing more: the reward lists wait for the next
    one, as they would sign in with a password it may just have refused (#256).
- **R9.9** Once paizo.com refused the stored password, the app doesn't send it again by itself, also not at a later
  launch (#256; the suite's rule, tabletop-kit's accounts R4.4 to R4.9): a row of refused sign-ins could lock the
  account. Only signing in or updating the password in Accounts sends one, and the status bar says so, with
  Paizo's own words when the refusal has just come. Refresh doesn't send it.
  - A password that iCloud Keychain brought after the refusal is sent once.
  - Without an answer, the stored password is sent at most twice in one run of the app, whatever asks for it. After
    that, each Refresh the user presses may send it once more.
  - A refusal is an answer with paizo.com's sign-in form, after which the account page still asks for a password. An
    answer the app can't tell counts as a lost one.
  - Requests that need a sign-in at the same time share one.
  - Only a yes, or the date of the refused Keychain item, is kept, in the app's settings on the device.
- **R9.6** Every source book the bundled item data comes from is named in exactly one of the notices the app
  ships: the ORC License's attribution notice or the Open Game License's Section 15. An import that meets a
  source it can't attribute fails, so no item ships without its book's notice.

## R12 Style (chronicle-keeper#79)
- R12.1 **Style** is a setting on each device: **Painted** (the default) or **Flat**. Without the painted art there is no
  setting, and the app is Flat. On the Mac it is a Style submenu of the View menu; on iPhone and iPad, a Style
  submenu of the Account menu, beside Accounts…. It is the suite's one Style setting (tabletop-kit#191, key "style"),
  and a choice takes effect at once.
- R12.2 Painted, a character's page wears its game's skin from tabletop-kit: Parchment for Pathfinder, Starship for
  Starfinder. With no character selected it is Parchment.
- R12.3 The character list shows both: each campaign's section is in its own game's skin.
- R12.4 The character's header and a session's adventure are subjects; adventures, the ledger, boons and the notes form
  are sections; a session's details and chronicle sheet are notes.
- R12.5 Reputation and Fame hang on banners (Parchment) or plates (Starship), the level on a pennant or a hexagon.
- R12.6 Small and warning text is readable on every painted ground (4.5 to 1). Color is never the only signal.
- R12.7 Painted, the sections of a page are equally wide, and a ledger group's title is as wide as the rows under it.
- R12.8 In both styles the starting level, where there is a choice, comes before the default track, on one row where
  both fit.
- R12.9 Painted, the adventures' Date/Level choice is two painted buttons, the chosen one in the primary face; VoiceOver
  reads each as a button, the chosen one selected, as it does the segmented control's. Flat keeps the system's
  segmented control (chronicle-keeper#90).
- R12.10 A character's page at least 1,000 points wide (a 13-inch iPad in landscape, a smaller iPad in landscape with
  the sidebar hidden, a wide Mac window) has two columns, the second three eighths of the width: the header, the
  adventures and the boons; the reputation banners, the ledger and the notes. Each column stacks its own sections,
  so many banners leave no gap beside the header. Where one of a pair is missing, the other spans both columns: the
  header of a Starfinder 2e character, which has no reputation, and the adventures of a character without a ledger.
  Narrower, the sections follow one another in one column: header, banners, adventures, ledger, boons, notes.
  Changing between them keeps what each section holds, such as a purchase being typed. Both styles alike
  (chronicle-keeper#93).
- R12.11 An adventures section narrower than 560 points (an iPad mini in portrait with the sidebar open, a narrow
  window) gives each session two lines instead of six columns, as on an iPhone, so its title can always be read and
  opened (#191). It doesn't change between them while a row has something open, such as the confirmation of a sheet:
  what is typed there stays when the iPad is turned.
  Its facts take one line, or two where one is too short, with the note about its XP beside or below the XP (#270).
  When that changes, the explanation of an estimated date closes.
  At the accessibility text sizes, on every device, each session instead shows its title, date, level and track,
  kind with XP and reputation, and progress under one another, and none of these wraps inside a word. What a
  section has beside its title goes under it there, the adventures' sort order on a line of its own (#225).
- R12.12 The ledger's lines show every column (treasure and earned income, bought and sold, balance) where they
  fit; where they don't, a purchase's figures go on a second line under its name. A line with a field (starting
  gold or credits, gold or credits earned) first keeps its label beside the field and its balance, wrapped between
  words and never cut, under "Amount" and "Balance": in the second column of an iPad's page and on an iPhone, where
  "Starting credits" takes two lines beside its field (#211).
