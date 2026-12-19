# Architecture

## Components

```
Android app (Kotlin) --moves--> Game server (Node.js) --> Bought services
                                   |  ^                    (Play Integrity, ID/age,
                              reads/writes                  location, payments)
                                   v  |
                              Redis + PostgreSQL
                                   |
                          finished games
                                   v
                         Analysis workers (Python)
                                   |
                                 flags
                                   v
                         Review dashboard (staff)
                                   |
                              decisions --> PostgreSQL --> server applies them
```

## Responsibilities

| Component | Owns |
| --- | --- |
| Android app | Rendering the board, sending moves, screen blocking, overlay hiding, collecting integrity and location tokens, app-leave logging |
| Game server | Move validation (chess.js), clocks, results, matchmaking, ledger writes, verifying integrity tokens, calling vendors |
| Redis | Matchmaking queue, games in progress |
| PostgreSQL | Games, ratings, accounts, double-entry ledger, flags, review decisions |
| Analysis workers | Per-move Stockfish and Maia-2 analysis of finished money games; produce flags |
| Review dashboard | Internal web page for staff to review flags and appeals. Staff only; no gameplay |

## Rules

- The client is untrusted. Every move and clock is decided by the server.
- Analysis workers read finished games from a queue and never touch the ledger.
- Staff decisions are written to PostgreSQL; the server applies penalties and releases or holds payouts.
- Lichess splits its WebSocket server from game logic with Redis. Copy the idea, never the code (AGPL).

## Licences

| Tool | Licence | Where it may run |
| --- | --- | --- |
| Stockfish | GPLv3 | Our servers only |
| python-chess | GPL-3.0 | Our servers only |
| Maia-2 | MIT | Our servers |
| Maia-3 | Unconfirmed | Not until confirmed |
| chess.js | BSD (variant unconfirmed) | Game server |

## Unknowns

Maia-2 speed on ordinary servers and analysis cost per game. Benchmark before setting entry fees.
