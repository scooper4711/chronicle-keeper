# A record as 1.5.0 leaves it

`LeftNumberTests` reads it (#308). Made-up data.

1. 1.6.0's code wrote a record with three chronicle sheets that wait for their sessions, each with gold and a Chronicle number. The first also has income, a Replay, a pregen, a correction, a choice of when its credit applies, and a purchase after it.
2. The code of the tag `v1.5.0` loaded it, with an account that lists the sessions of the first two, one of them for another character. It gave the first sheet to its session by itself and the second one when told to, as when the player confirms it. It saved these files.

1.5.0 moved everything but the numbers, which it doesn't know. The files are never written again by newer code.
