# Contributing to Chronicle Keeper

Thank you for helping with Chronicle Keeper. It keeps a record of every character on the user's Paizo Organized Play account (adventures played, reputation, XP and level), on the Mac, the iPad and the iPhone. It is part of the
[Tableside Toolkit](https://github.com/scooper4711/scrollkeeper#tableside-toolkit), free tools for Pathfinder and
Starfinder players and GMs, kept by one maintainer in spare time.

## Before you start

- Small fixes can go straight to a pull request.
- For anything bigger (a feature, a change in behavior, a new dependency), open or comment on an issue first, so we
  can agree on the design before you write the code.
- One change per pull request.

## Setting up

You need macOS 26 and Xcode 26 (Swift 6), as CI uses, and [SwiftLint](https://github.com/realm/SwiftLint)
(`brew install swiftlint`).

```sh
git clone https://github.com/scooper4711/chronicle-keeper.git
cd chronicle-keeper
make build
make test
```

Launch with `-demo` (`open "build/Chronicle Keeper.app" --args -demo`) to try the app with a made-up account, without a
Paizo sign-in. `make simulator` runs the iPad app and `make uitest` its interface tests. To run on a device, put
your developer team in `ios/Local.xcconfig`; `ios/Signing.xcconfig` says how, and what to set for iCloud.
The `Artwork/` folder is a private submodule of licensed art. You don't need it: without it the app shows a symbol
for Fame. Leave the submodule pointer alone in your commits.
Never commit credentials, cookies, page captures or anything from a real account, in code, tests or screenshots:
real captures stay in the gitignored `tmp/`, and the fixtures are sanitized by hand.

## Making a change

### Code

Match the code around your change, and:

- **Functions** do one thing: under 20 lines ideally, 50 at most, with two arguments or fewer (four or more become a
  parameter object). No Boolean flag arguments: write two functions.
- **Files** under 300 lines (500 at most); lines under 120 characters.
- **Complexity** under 5 where you can, never 15 or more. Say why next to any SwiftLint rule you silence.
- **Empty values over `nil`**: return an empty array or string, or an `Optional` the caller must handle.
- **Errors** say what was being done and what went wrong.
- **Names** are whole words, one word per concept. Public before private, callers before the functions they call,
  positive conditions (`isValid`, not `!isInvalid`).
- **Repetition**: factor code out the third time it appears, when the copies mean the same thing.
- **No unrelated reformatting**; leave the code you touch cleaner than you found it.
- **Doc comments** say what something is for and why it works as it does.
- **American English** everywhere, interface text and commit messages included.

`make lint` (SwiftLint, strict) must be clean.

`make hooks` turns on a pre-commit hook for your clone and its worktrees. It runs `make lint-staged`, which lints the whole repository as CI does and fails only when a problem is in a file the commit holds. It judges the file as it is on disk, so a partly staged file can fail on lines the commit doesn't hold. CI remains the judge.

A module holds at most 5,000 lines of code, comments and blank lines not counted, or its own ceiling in
`code-lines.tsv`; CI fails one that is over. After a build, `ruby .build/checkouts/tabletop-kit/scripts/code-lines.rb`
shows each one's size. A module may import only what `Package.swift` lists for it, and what those modules depend on.

### Tests

- New behavior gets tests; a bug fix gets a test that would have caught it.
- Test code meets the same standard, apart from length. Use the shared helpers and fixtures.
- `make coverage` fails below 80% of the lines or regions of `Chronicle KeeperKit`. Code you add or change should be at
  80% or more too. SwiftUI views aren't measured, so keep logic in types that are.
- **Never commit with a failing test.** A failing test is a signal that something another feature relies on has
  changed: find out why, rather than skipping or loosening it.

### Specs

Features are described in `docs/specs/chronicle-keeper/`: `requirements.md` (numbered, such as R4.3) and `design.md`.
Update both in the same pull request as the behavior.

### Paizo's and others' material

The repository holds no Paizo text, art or PDFs, and no page captured from a real account. Don't commit any Paizo
material, screenshots of it, nor other publishers' art (such as Rexard's packs, which the app uses only through a
private submodule) or fonts whose licenses don't allow it.

It works with the user's own characters through their paizo.com account. Tests use sanitized fixtures (fictional
names, player number 123456) and a demo account.

## Commits

- **Signed commits are welcome**
  ([SSH or GPG signing](https://docs.github.com/en/authentication/managing-commit-signature-verification)), but not
  required: `main` accepts only verified commits, so the maintainer re-signs unsigned ones before merging. You stay
  credited as the author.
- Each commit is one coherent step that builds and passes its tests.
- Start the message with a type (`feat`, `fix`, `refactor`, `docs`, `test`, `style`, `chore`, or `chore(ci)` for
  CI), then a capitalized summary of what changes for the user, with no period:
  `feat: Roll a group's initiative from one die`. The body says why.
- When a user would notice the change, add a line under `## [Unreleased]` in `CHANGELOG.md`, written for
  users. Changes to CI, tests and dependencies need none.

## Pull requests

1. Branch from `main` and keep up to date with it.
2. Run `make lint` and `make coverage` before you push; CI runs the same. CI on a first pull request from a fork
   waits for the maintainer's approval.
3. Say what changes, why, and how you checked it (tests, what you tried, on which devices). Link the issue, and add
   screenshots for interface changes.

## Issues

[Open an issue](https://github.com/scooper4711/chronicle-keeper/issues) for a bug or an idea. For a bug, give the app's
version (About Chronicle Keeper), the device and system version, and what you did, expected and got. Leave Paizo content
out of screenshots.

## License

Chronicle Keeper is under the [MIT License](LICENSE); your contributions are too.
