# CLAUDE.md

Real-money head-to-head chess. Two players pay equal entry fees, winner takes the pot minus a 10% platform fee. Android app only. Read `docs/` before changing anything; this file holds the rules that must not be broken.

## Stack (decided)

- Android app: Kotlin, native. Shows the game only; no game logic is trusted.
- Game server: TypeScript on Node.js, WebSockets, chess.js. Server-authoritative for moves and clocks.
- Redis: matchmaking queue, live games. PostgreSQL: games, ratings, double-entry money ledger.
- Analysis workers: Python with python-chess, Stockfish, Maia-2. Server-side only.
- Launch market: Zambia only. Currency ZMW. Payments via mobile money (MTN, Airtel, Zamtel) through an aggregator; KYC by NRC; location check is country-level. Vendors not chosen. Ignore US-state items (GeoComply state checks, US payment vendors).
- Docs source of truth: `docs/`. Printable design doc: `design.typ` (compile with `typst compile design.typ`).

## Hard rules

1. Never trust the client. The server validates every move, runs every clock, and decides every result.
2. Never ship GPL code (Stockfish, python-chess) inside the app. Analysis runs on our servers only.
3. Never copy Lichess `lila`, `kaladin` or `irwin` code (AGPL / unconfirmed licence). Study the design only.
4. Money is a double-entry ledger. Every entry fee, held pot, fee and payout is a paired record. Amounts are integer minor units, never floats. Money code needs tests before merge.
5. Wording in UI, copy and code comments: "entry fee" and "prize", never "bet" or "wager". The platform never plays or takes a side.
6. Computers flag, people decide. No automatic account closure or confiscation. Players can appeal.
7. Run the Play Integrity check at match start and before every withdrawal. Do not cache verdicts.
8. Set `FLAG_SECURE` on every game screen. Log every app-leave during a game.
9. Do not add web, iOS or desktop money play. No platform without screen-capture blocking. (`ios/` is a practice-only build with no money.)
10. No spectator betting.

## Do not assume (open decisions)

The Zambian licence and regulator, tax on the fee, store route, 10% fee split, draw rule, disconnect rule, beginner limits, payments, KYC and hosting location. See `docs/DECISIONS.md`. Ask before building anything that depends on them. Do not handle real money before the Zambian lawyer's answers in `docs/LEGAL.md`.

## Facts that are unverified

Maia-3 licence, chess.js exact BSD variant, FLAG_SECURE vs Gemini/Circle to Search, Maia-2 server speed and cost, whether skill-game states need certified geolocation. See `docs/LEGAL.md`.

## Not legal advice

All legal notes are research. A gaming lawyer in the launch market must review before real money is handled.
