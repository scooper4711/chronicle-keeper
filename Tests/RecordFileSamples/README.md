# Samples of the backup and import files

Made-up records in the files that Chronicle Keeper writes and reads (#310). Chronicle Keeper for Android reads them in its tests too. `SharedSampleTests` keeps them in step with the app, and says how to write them again.

| Folder | What it is |
| --- | --- |
| `backup/` | What the app writes, with every field in use |
| `through-a-spreadsheet/` | The same, as a spreadsheet with decimal commas saves it |
| `backup.zip` | The tables of `backup/` with the files beside them, in their folders |
| `by-hand/` | What a player could write, with lines that can't be read or mean two things |

`expected.json` is what the first two hold, in the form in which the app saves it. Money is in copper there: a gold piece is 100, a credit is 10.

**Still to come:** reading a Chronicle's number from the sheet (#308). Then `sheets.csv` gets a Chronicle column, and Chronicle From in `sessions.csv` can say "sheet". Until then that word is read like "typed".
