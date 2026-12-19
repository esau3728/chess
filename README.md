# Real-money chess app

Head-to-head chess where both players pay an entry fee and the winner takes the pot minus a 10% platform fee. Android only. Cheating is checked by Stockfish and Maia-2 move analysis.

Status: design stage. No code yet. Launch market: Zambia only. Zambian licence and regulator still to be confirmed with a local gaming lawyer.

## Documents

| File | Contents |
| --- | --- |
| `CLAUDE.md` | Rules for anyone (or any AI) working in this repo |
| `design.typ` | Printable design document (Typst) |
| `docs/ARCHITECTURE.md` | Components, data flow, tech choices |
| `docs/SECURITY.md` | Android screen blocking, device checks, install route |
| `docs/MATCHMAKING.md` | Ratings, floor, beginner area, anti-sandbagging |
| `docs/ANTICHEAT.md` | Stockfish + Maia-2 analysis, signals, review process |
| `docs/MONEY.md` | Entry fees, pot, ledger, payouts, holds |
| `docs/LEGAL.md` | Markets, licences, known risks |
| `docs/DECISIONS.md` | Decided and open decisions |
| `docs/ROADMAP.md` | Build phases and gates |

## Build the printable design

```
typst compile design.typ
```
