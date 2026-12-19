# Matchmaking and ratings

Goal: losing on purpose (sandbagging) never earns easier opponents.

## Rules

1. Rating system: Glicko-2. Each rating has a certainty value. Low certainty means low stakes.
2. Matching rating = highest of: win/loss rating; move-quality rating (Maia-2 estimate, used after launch once tuned); floor about 200 points below the player's best rating. The floor drops only when move quality shows real decline.
3. Only paid games change the money rating.
4. Beginner area: first 50 paid games, low stakes, beginners only. Leaving is permanent.
5. Automatic matching only. No lobby. Opponent history hidden. Friend challenges have a stake cap and are checked for collusion.
6. Match window starts wide, narrows as the player base grows.
7. One verified person, one account (ID check plus device and card checks).

## Penalties

Warning, then separate player pool, then account closure (as Chess.com). Terms allow withholding winnings from confirmed cheating. A person decides.

## Why no fee surcharge for rating drops

Simulation of 5,000 honest players over 300 games: 39% would pay at least 5% extra at any moment. A sandbagger winning 90% of games stays profitable until the fee reaches about 44%. A surcharge hurts honest players and does not stop sandbagging.

## Known downsides of the floor

- Genuinely declining players get stuck facing stronger opponents (mitigated by move-quality evidence).
- Fresh accounts escape the floor (mitigated by one verified account).
- Strong newcomers who never peaked here (mitigated by move quality).
- Long waits at launch (mitigated by a wide initial window).

## To tune after launch

Floor size, beginner game count, stake caps, certainty thresholds per stake. Needs a few thousand paid games.
