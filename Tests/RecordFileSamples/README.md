# Samples of the backup and import files

Made-up records in the files that Chronicle Keeper writes and reads (#310). Chronicle Keeper for Android reads them in its tests too. `SharedSampleTests` keeps them in step with the app, and says how to write them again.

| Folder | What it is |
| --- | --- |
| `backup/` | What the app writes, with every field in use |
| `through-a-spreadsheet/` | The same, as a spreadsheet with decimal commas saves it |
| `backup.zip` | The tables of `backup/` with the files beside them, in their folders |
| `by-hand/` | What a player could write, with lines that can't be read or mean two things |
| `import/` | What an import makes of files like these, see below |

`expected.json` is what the first two hold, in the form in which the app saves it. Money is in copper there: a gold piece is 100, a credit is 10.

## Imports

`import/record.json` is what the app has before each case: the characters, their sessions, a small item list, the time, and under `kept` what the player added. Each folder in `import/cases` is one import:

- The `.csv` files, chosen together in the order of their names.
- `answers.json`, where there are any: the player's answers, by the file's name. The app keeps them by the file's ID.
- `expected.json`: the preview, and under `afterward` what is kept once it is written. An answer with nothing more to say is a word, such as `"adds"`; otherwise it is an object, such as `{"waits": {"notPlayed": {"adventure": "6-99"}}}`.

`SharedImportTests` keeps them in step with the app, and says how to write them again.

## Still to come

Reading a Chronicle's number from the sheet (#308). Then `sheets.csv` gets a Chronicle column, and Chronicle From in `sessions.csv` can say "sheet". Until then that word is read like "typed".
