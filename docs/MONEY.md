# Money flow

## Basics

Both entry fees go into a held pot before the first move. The 10% platform fee comes out of the pot; the rest goes to the winner. Example: $10 entry each, pot $20, winner $18, platform $2. FanDuel Faceoff charges 10% to 12.5% for the same format.

## Results

| Result | Pot |
| --- | --- |
| Win | Winner gets pot minus 10% |
| Draw | Recommended: full refund to both (not yet decided) |
| Disconnect | Recommended: clock keeps running, loss on timeout (not yet decided) |
| Winner flagged | Payout held until a person reviews |
| Cheating confirmed | Not decided; likely returned to the honest player |

## Ledger rules

- Double-entry in PostgreSQL. Every entry fee, held pot, fee and payout is a paired record.
- Integer minor units (cents), never floats.
- Entries are append-only. Corrections are new entries.
- The licensed payment partner holds actual cash. Whether the law requires segregated accounts depends on the market.

## Withdrawals

- Fresh Play Integrity check on every withdrawal.
- Large or flagged winnings held 24 to 72 hours.
- Instant payouts via bank (Real Time Payments) or debit card are offered by some vendors.

## Currency and payments (Zambia)

Amounts are in Zambian kwacha (ZMW), stored as integer ngwee. Mobile money (MTN, Airtel, Zamtel) is the likely rail, through an aggregator. Candidates found: Flutterwave (approval required), MoneyUnify (reported 2.5% plus ZMW 1 per collection; some payout features "coming soon"), Eversend (Airtel payouts), Zoyk, Nuvei (Zamtel payouts). None verified, and no official MTN, Airtel or Zamtel merchant documentation was found. Confirm payouts for gaming prizes are allowed. US vendors (Finix, Aeropay, Yaspa, TabaPay) do not apply.

## Tax

A Betting Levy is reported in Zambia (rates conflict: 25% of takings, or 5% of deposits plus 5% of withdrawals). Ask the lawyer how it interacts with the 10% fee. The ledger must record tax as its own entries.

## Undecided

10% fee split between the chess company and its partner. Draw and disconnect rules. Beginner stake and winnings caps.
