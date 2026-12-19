# Roadmap

## Phase 0: before building

- Choose launch market
- Gaming lawyer review
- Choose store route

Gate: legal go-ahead.

## Phase 1: launch

- Verified accounts (KYC), one account per person
- Glicko-2 ratings, floor, beginner area, automatic matching
- Android app with FLAG_SECURE, overlay hiding, Play Integrity
- Server-authoritative game server, clocks, ledger
- Stockfish + Maia-2 analysis and flags, review dashboard
- Payout holds, withdrawals, payments vendor, location checks if required

## Phase 2: after launch

- Move-quality rating used in matching
- Narrower match windows
- Maia-3, if its licence allows

Gate: a few thousand paid games analysed.

## First prototype (suggested)

1. Script: take a finished game, run Stockfish and Maia-2 per move, print a computer-like vs human-like score.
2. Android test screen: verify FLAG_SECURE against Gemini and Circle to Search on a Pixel.
3. Benchmark Maia-2 speed and cost.
