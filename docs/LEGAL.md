# Legal and market notes

Research from web searches, December 2026. Mostly commercial guides and law-firm summaries, not official Zambian sources. Not legal advice. A Zambian gaming lawyer must review before real money is handled.

## Launch market: Zambia only

Decided: Zambia is the only launch market. Currency is the Zambian kwacha (ZMW).

### What the sources say (conflicting, unverified)

| Topic | Finding |
| --- | --- |
| Regulator | Most sources name the Betting Control and Licensing Board (BCLB). One names the Lotteries and Gaming Board of Zambia (LGBZ). Confirm which with the Ministry of Tourism or the Gazette |
| Online licence | No dedicated online gambling statute found. Sources disagree on whether a standalone online betting licence exists (one says BCLB issues one, three-year term; another says licences are tied to premises under the Betting Control Act) |
| Reform | A consolidated gaming bill is reported as Cabinet-approved, folding in older statutes. Passage not confirmed |
| Fees | Inconsistent: about ZMW 20,000 (online) reported; a proposal of over ZMW 1,000,000 for three years is reported but unconfirmed |
| Tax | Betting Levy reported introduced in 2026 to replace income tax on gaming. Rates conflict: 25% of gross takings; or 5% on deposits plus 5% on withdrawals; older sources say 40% income tax. Further changes proposed for 2027 |
| Skill games | No source addresses skill games or skill contests at all |
| Data protection | Data Protection Act, 2021 in force from 1 April 2021. Registration of controllers with the Data Protection Commissioner. One source says personal data must generally be stored on servers in Zambia, with exceptions by statutory instrument |

### Questions for the Zambian lawyer (must answer before launch)

1. Is paid head-to-head chess a "betting" or "gaming" activity needing a licence, or a skill contest outside the Betting Control Act? Which regulator decides?
2. Which licence applies, what does it cost, how long does it take, and can it be held by a startup?
3. Which tax applies to our 10% fee and to player deposits and withdrawals (Betting Levy rate, who collects, who pays)?
4. Must player funds be held in a segregated or trust account? In a Zambian bank?
5. Data localisation: must servers and KYC data be in Zambia? Do we register with the Data Protection Commissioner?
6. KYC and age rules: is the National Registration Card (NRC) acceptable? Minimum age (assume 18)?
7. Advertising and responsible-gaming obligations (limits, self-exclusion).
8. Are mobile-money payouts for gaming prizes allowed, and does the operator need approval from the Bank of Zambia or the mobile-money providers?

### Implications for the design

- US-only items drop out: state-level location checks (use country-level IP plus GPS check instead), US payment vendors, US state exclusion lists.
- Google Play: Zambia is not in the country list found for approved gambling apps. Assume direct download or another store. Confirm on Play Console Help.
- Payments: mobile money (MTN, Airtel, Zamtel) via an aggregator is the likely rail. See `MONEY.md`.
- KYC: NRC-based verification; provider unknown. Check data-localisation first.
- Hosting: decide after the data-localisation answer.

## Other markets (not launching)

| Market | Status |
| --- | --- |
| United States | No federal ban; state by state. FanDuel Faceoff is in about 29 to 31 states |
| India | Banned since 1 May 2026, including skill games |
| United Kingdom | Pure skill outside "gaming"; staking on own game unclear |

## Competitors (general)

FanDuel Faceoff (10% to 12.5%), Skillz/FIRY (about 14% to 18%, third-party estimate), Chess Payday, Chess for Cash, Chess Kings + Lucra, Amped Chess, crypto sites (Arcadia Games, Pawnz, CAISSA, Ultrachess). Chess.com and Lichess do not allow wagering. Zambian competitors not researched. Offshore operators (e.g. Megapari) accept Zambian players with mobile money.

## Position

Players paying to enter their own chess game can be framed as a skill contest because chess has no chance element, but Zambian law on this is unconfirmed. Use "entry fee" and "prize". The platform never plays or takes a side. No spectator betting.

## Unverified

- Everything in the Zambia table above
- GPL obligations of running Stockfish server-side (believed not triggered; lawyer to confirm)
- Maia-3 licence; chess.js BSD variant
- Vendor prices and claims (from vendor pages)
