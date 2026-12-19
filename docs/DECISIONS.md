# Decisions

## Decided

| Decision | Choice |
| --- | --- |
| Launch market | Zambia only (currency ZMW) |
| Format | Head-to-head, equal entry fees, winner takes pot minus 10% |
| Platform | Android app only |
| Rooted phones | Cannot play for money |
| Matching | Automatic; highest of win/loss, move quality, floor |
| Rating system | Glicko-2 |
| Beginner area | First 50 paid games, permanent exit |
| Anti-cheat | Stockfish + Maia-2, human decides |
| Surcharge for rating drops | Rejected |
| Stack | Kotlin, Node.js/TypeScript, Redis, PostgreSQL, Python workers |
| Practice rating | Glicko-2 (start 1500, RD 350), one rating for all time controls; every practice game counts, including against the computer, except games that end before both sides move. The computer levels are rated too, starting at 800 / 1200 / 1500 (guesses that adjust with results). Kept separate from the prize rating, which only paid games against people will change |
| Practice sign-in | Optional Google sign-in (GoogleSignIn-iOS, Apache 2.0; server checks tokens with `jose`, MIT). Identity only: it is not KYC, and prize play still needs the NRC check. Before an App Store release, Apple's rule on third-party login (guideline 4.8) likely means also offering Sign in with Apple |
| App look | Native on each platform (SwiftUI, Kotlin), copying CraftLink's shadcn style by hand: dark stone greys, walnut brown primary, Geist font (SIL OFL, licence bundled) |

## Open

| # | Question | Recommendation |
| --- | --- | --- |
| 1 | Zambian licence and regulator (see `LEGAL.md` questions) | Hire a Zambian gaming lawyer first; nothing money-related launches before the answer |
| 2 | Store route | Direct download or another store; Zambia not in the Play gambling country list found |
| 3 | 10% fee split | Business decision; code does not depend on it |
| 4 | Fee vs Betting Levy | Ask lawyer whether 10% is before or after tax, and who pays the levy |
| 5 | Draw rule | Full refund to both |
| 6 | Disconnect rule | Clock keeps running; loss on timeout |
| 7 | Beginner stake and winnings caps (in ZMW) | Owner sets numbers |
| 8 | Payments provider (mobile money aggregator) | Shortlist after lawyer answers #1 |
| 9 | KYC provider and NRC verification | Check data localisation first |
| 10 | Hosting location (data localisation) | Decide after lawyer answers |
| 11 | FLAG_SECURE vs Gemini on Pixel | Test in first prototype |
| 12 | Maia-3 licence | Start with Maia-2 |
| 13 | Maia-2 speed and cost | Benchmark |

#1 gates everything involving real money.
