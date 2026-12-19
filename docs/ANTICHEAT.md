# Anti-cheat

Every money game is analysed per move by two engines on our servers.

- Stockfish: what a computer would play.
- Maia-2: how likely a human at the player's rating is to play each move; also estimates rating from moves.

A player who keeps finding computer moves that almost no human at their level would find is flagged for human review.

## Signals

- Engine match vs human likelihood per move (main signal)
- Move timing: same time for easy and hard moves
- App-leave events during the game
- Sudden jump against the player's own history
- Play Integrity results

## Review process

- One game proves nothing; scores accumulate over many games (careful cheaters use an engine for 2 or 3 key moves).
- Computers flag; a person decides every penalty. Players can appeal.
- Large or flagged winnings are held 24 to 72 hours before withdrawal.
- Analysis reads moves only, so AI assistants, a second phone or a friend are caught the same way.
- A human-like engine (Maia at a higher rating) is caught by the self-history signal, and the move-quality rating then moves the player up to matching strength.

## Other threats

- Collusion (two accounts passing money): repeated pairings, one-sided results.
- Sandbagging: see `MATCHMAKING.md`.

## Tools

Stockfish (GPLv3) and python-chess (GPL-3.0): servers only. Maia-2 (MIT). Maia-3: licence unconfirmed, do not use yet. Lichess Irwin and Kaladin: ideas only.

## Risks

- False accusations are the biggest risk. Never auto-punish.
- Detection algorithms are not published, to avoid helping cheaters.
- Cost per analysed game is unknown. Benchmark.
