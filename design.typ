// Real-money chess app: design document
// Compile: typst compile design.typ
// Style copied from Daily_Report_2026-12-17.pdf. Swap the font names below
// if you have the exact template fonts.

#let doc-title = "Real-money chess app: design"
#let doc-date = "19 December 2026"

#set document(title: doc-title)
#set page(
  paper: "a4",
  margin: (x: 2.5cm, top: 2.4cm, bottom: 2.6cm),
  footer: context [
    #set text(size: 8pt)
    Chess app · Design document · #doc-date
    #h(1fr)
    Page #counter(page).display() of #counter(page).final().first()
  ],
)
#set text(font: ("Inter", "Helvetica Neue", "Arial"), size: 10pt)
#set par(leading: 0.7em, spacing: 1em)
#set list(marker: [–], indent: 0pt, body-indent: 0.7em, spacing: 0.8em)
#set enum(indent: 0pt, body-indent: 0.7em, spacing: 0.8em)
#set table(stroke: 0.5pt + luma(200), inset: 7pt)
#show table.cell.where(y: 0): set text(weight: "semibold")
#show link: set text(fill: rgb("#1a56b0"))
#show raw: set text(size: 9pt)

#show heading.where(level: 1): it => {
  v(1.1em)
  block(text(size: 13pt, weight: "semibold", it.body))
  v(0.2em)
}
#show heading.where(level: 2): it => {
  v(0.6em)
  block(text(size: 10.5pt, weight: "semibold", it.body))
  v(0.1em)
}

#let rule = {
  v(0.4em)
  line(length: 100%, stroke: 0.5pt + luma(90))
  v(0.2em)
}

// Header block
#text(size: 8pt, weight: "semibold", tracking: 0.12em)[#upper[Chess app · Design document]]
#v(0.3em)
#text(size: 26pt, weight: "bold")[Real-money chess app]
#v(0.2em)
#text(size: 11pt)[Design · #doc-date]
#v(0.3em)
#text(size: 9pt)[Prepared for the product owner. Research from web searches, December 2026. Not legal advice.]

#rule

= Summary

Two players each pay the same entry fee and play one game of chess. The winner takes the pot minus a 10% platform fee. Money games run only in an Android app, and a chess engine checks every money game for cheating. The launch market is Zambia only, with money in Zambian kwacha. The Zambian licence and regulator are not yet confirmed, and they decide the app store route and the money rules.

- *Game format.* Head-to-head, equal entry fees, winner takes the pot minus 10%.
- *Wording.* "Entry fee" and "prize", never "bet". The platform never plays or takes a side.
- *Spectator betting.* Not offered. It would need a sports-betting licence.
- *Platforms.* Android app only. No web, iPhone or desktop version.
- *Rooted or modified phones.* Cannot play for money.
- *Matchmaking.* Automatic only, by the highest of three ratings.
- *Anti-cheat.* Stockfish and Maia-2 analyse every money game. A person decides penalties.

#rule

= Platform and device security

Money games run only in the Android app. Android is the only platform where the app can both block screen capture and verify that the phone has not been tampered with.

#table(
  columns: (auto, 1fr, auto),
  [Platform], [Can the app block screen capture?], [Decision],
  [Android], [Yes, with `FLAG_SECURE`], [Supported],
  [Web browser], [No. It can only detect tab switching], [Not offered],
  [iPhone], [No. Recording can be detected, not blocked], [Not offered at launch],
  [Mac], [No reliable method since macOS 15], [Not offered],
  [Windows], [Yes, with `WDA_EXCLUDEFROMCAPTURE`], [Not offered at launch],
)

== Protections inside the app

+ *Screen protection.* Every game screen sets `FLAG_SECURE`. Android then blocks screenshots, screen recording and casting. Circle to Search and Gemini's screen features work from screenshots, so they should see a black screen. Google has not confirmed this, so test it on a Pixel before launch.
+ *Overlay hiding.* On Android 12 and later, `setHideOverlayWindows(true)` hides other apps that draw over the board.
+ *Device check.* The Play Integrity API runs fresh at the start of every money match and before every withdrawal. The phone must return `MEETS_DEVICE_INTEGRITY`. Since May 2025 this verdict uses hardware-backed signals on Android 13 and later, which makes hidden root much harder.
+ *App-leave logging.* Every time a player leaves the app during a game is recorded and passed to anti-cheat.

Screen blocking does not stop a second device, such as another phone pointed at the board. Move analysis catches that case.

== Blocking rooted phones at install

Google Play can hide an app from rooted phones. Turning on device checks in the App integrity section of Play Console hides the listing from rooted or compromised phones and emulators, with no code needed. It only covers installs through Play, so the in-app device check is what actually stops a rooted phone from playing for money.

Google Play currently does not list real-money skill games. Its pilots in India and Mexico have ended. Play accepts only licensed, Google-approved gambling apps in a set list of countries. That leaves two routes:

#table(
  columns: (auto, 1fr, 1fr),
  [Route], [What it needs], [Rooted-phone protection],
  [Google Play], [A gambling licence in each launch country, Google's approval, free download, age and location blocks], [Play's device checks at install, plus the in-app check],
  [Direct download or another store], [No Play approval], [In-app check only. The device verdict still works on a certified phone],
)

#rule

= Matchmaking and ratings

Players are matched by the highest of three ratings, so losing games on purpose (sandbagging) never earns easier opponents.

+ *Rating system: Glicko-2.* Each rating carries a certainty value. New and returning players have low certainty and play low stakes. Higher stakes unlock as the rating settles.
+ *Matching rating is the highest of three:* the win/loss rating; the move-quality rating estimated by Maia-2 (used for matching after launch); and a floor about 200 points below the player's best rating. The floor drops only when move quality shows the player really got weaker.
+ *Only paid games change the money rating.* Losing on purpose always costs real money.
+ *Beginner area.* A player's first 50 paid games are against other beginners at low stakes. Leaving is permanent. FanDuel runs beginner contests the same way.
+ *Automatic matching only.* No lobby, and a stranger's history is hidden before the game. Friend challenges have a stake cap, and repeated games between the same two accounts are checked for collusion.
+ *Match window.* It starts wide at launch, while few players are online, and narrows as the player base grows.
+ *One verified person, one account.* ID checks plus device and payment-card checks block second accounts.

== Penalties

Confirmed rating manipulation leads to a warning, then a separate player pool, then account closure, as on Chess.com. The terms of service let the platform withhold winnings from confirmed cheating.

There is no fee surcharge for rating drops. A simulation of 5,000 honest players found that 39% would pay at least 5% extra at any moment. A sandbagger who wins 90% of games still profits until the fee reaches about 44%.

#rule

= Anti-cheat

Every money game is analysed move by move by two free engines. Stockfish shows what a computer would play. Maia-2 shows what a human at the player's rating would play. A player who keeps finding computer moves that almost no human at their level would find is flagged for review by a person.

#table(
  columns: (auto, 1fr, auto),
  [Tool], [Role and use], [Licence],
  [Stockfish], [Shows the computer's best move. Runs on our servers only, never inside the app], [GPLv3],
  [Maia-2], [Gives the chance that a human at a given rating plays a move, and estimates a player's rating], [MIT],
  [Maia-3], [Newer, more accurate. Switch to it if its licence allows], [Not confirmed],
  [Lichess Irwin and Kaladin], [Study the ideas, do not copy the code], [Not confirmed],
)

== Signals

- Engine match versus human likelihood for each move. This is the main signal.
- Move timing. Cheaters often spend the same time on easy and hard moves.
- Leaving the app mid-game.
- Playing unlike themselves, a sudden jump against the player's own history.
- Device check results from the Play Integrity API.

== Review process

- One game proves nothing. Scores build up over many games.
- The system only flags players. A person decides every penalty, and players can appeal.
- Large or flagged winnings are held for 24 to 72 hours before withdrawal.
- The analysis reads only the moves, so help from an AI assistant, a second phone or a friend is caught the same way.

#rule

= Money flow

Both entry fees go into a held pot before the first move. The 10% platform fee comes out of the pot, and the rest goes to the winner. With a \$10 entry each, the pot is \$20: the winner receives \$18 and the platform keeps \$2. FanDuel Faceoff charges 10% to 12.5% on the same head-to-head format.

#table(
  columns: (auto, 1fr),
  [Result], [What happens to the pot],
  [Win], [The winner receives the pot minus 10%],
  [Draw], [Not decided. A full refund to both is recommended],
  [Disconnect], [Not decided. A loss when the player's clock runs out is recommended],
  [Winner flagged], [The payout is held until a person reviews it],
  [Cheating confirmed], [Not decided. The pot is likely returned to the honest player],
)

The pot is held in a separate account until the result is final. Whether the law requires this, and how, depends on the launch market. The split of the 10% fee between the chess company and its partner is not decided.

#rule

= Legal and market

Paying to enter your own chess game is legal in many places as a skill contest, because chess has no element of chance. A gaming lawyer in the launch market must review the design before any real money is taken.

#table(
  columns: (auto, 1fr),
  [Market], [Status],
  [Zambia (launch)], [Sources found are commercial guides and conflict. The Betting Control and Licensing Board is the usual regulator named. No dedicated online gambling law found, and a consolidated gaming bill is reported but not confirmed passed. No source covers skill games. A Betting Levy is reported with conflicting rates. The Data Protection Act 2021 applies, and one source says personal data must be stored in Zambia],
  [United States, India, United Kingdom], [Not launching. US is state by state, India bans all real-money games, UK is unclear],
)

Questions for the Zambian gaming lawyer: whether paid chess needs a licence and which regulator decides; licence type, cost and eligibility; tax on the 10% fee and on deposits and withdrawals; whether player funds must be held in a trust account; data localisation and registration; NRC and age checks; and whether mobile-money payouts for prizes are allowed.

#rule

= Technology

Build a native Android app and a server that decides every move and clock. Free Python tools analyse finished games on our servers. ID checks, location checks and payments come from specialist vendors, chosen once the launch market is known.

#table(
  columns: (auto, auto, 1fr),
  [Part], [Choice], [Notes],
  [Android app], [Kotlin, native], [Screen blocking, overlay hiding, Play Integrity and location SDKs are all Android features],
  [Game server], [TypeScript, Node.js, WebSockets, chess.js], [Validates every move and keeps the clocks, so a modified app cannot cheat on rules or time],
  [Live state], [Redis], [Matchmaking queue and games in progress],
  [Database and ledger], [PostgreSQL], [Games, ratings and a double-entry ledger of every fee, pot and payout],
  [Analysis workers], [Python, python-chess, Stockfish, Maia-2], [Run on our servers only, never in the app],
  [Device check], [Play Integrity API], [Verified by the server, so a modified app cannot report a pass],
  [ID and age check], [Veriff, Sumsub or Persona], [Vendors state about \$0.80 (Veriff) and \$1.35 to \$1.85 (Sumsub) per check],
  [Location check], [GeoComply or Radar], [Certified geolocation is required for sportsbooks and casinos in licensed US states. Not confirmed for skill games],
  [Payments], [Nuvei, TabaPay, Finix, Aeropay or Yaspa], [Mainstream processors generally decline real-money gaming. Chosen after the market and licence],
  [Review dashboard], [Internal web page], [Where staff review flags and appeals. Staff only],
)

Stockfish and python-chess are GPL-licensed, so they stay on our servers. Lichess's server code (lila) is AGPL, so we study its design and do not copy it. Tool choices are recommendations. Vendor prices and claims come from the vendors' own pages.

#rule

= Build order

- *Before building.* Choose the launch market, get a gaming lawyer's review, and choose the store route.
- *Launch.* Verified accounts, Glicko-2, rating floor, beginner area, screen block, device check, Stockfish and Maia-2 flags, person review and payout holds.
- *After launch.* Move quality in matching, narrower match windows, and Maia-3 if its licence allows. This waits for a few thousand paid games to tune against.

#rule

= Open questions

- Which Zambian licence and regulator apply to paid chess, and what do they cost?
- How does the 10% fee interact with the Betting Levy?
- Store route: Zambia is not in the Google Play gambling country list found, so direct download or another store is likely.
- Which mobile-money aggregator, and are prize payouts allowed? Which KYC provider, and where must data be hosted?
- How is the 10% fee split between the chess company and its partner?
- Draw rule: a full refund, or each half returned minus the fee?
- Disconnect rule: a loss when the clock runs out, or something else?
- Beginner area limits: maximum stake and maximum winnings?
- Does `FLAG_SECURE` block Gemini and Circle to Search on a Pixel? Test before launch.
- What licence covers Maia-3's code and model files?
- How fast does Maia-2 run on ordinary servers, and what does analysis cost per game?

#rule

= Sources

Found through web searches in December 2026. Check each one before relying on it.

- #link("https://developer.android.com/security/fraud-prevention/activities")[Android: Secure sensitive activities]
- #link("https://developer.android.com/google/play/integrity/overview")[Play Integrity API overview]
- #link("https://support.google.com/googleplay/android-developer/answer/13857328")[Play Console Help: store listing integrity checks]
- #link("https://support.google.com/googleplay/android-developer/answer/12918670")[Play Console Help: real-money gaming pilots]
- #link("https://stockfishchess.org/about/")[Stockfish]
- #link("https://github.com/CSSLab/maia2")[Maia-2]
- #link("https://github.com/CSSLab/maia3")[Maia-3]
- #link("https://github.com/lichess-org/kaladin")[Kaladin]
- #link("https://dl.acm.org/doi/10.1007/978-3-031-34017-8_14")[Towards Transparent Cheat Detection in Online Chess]
- #link("https://lichess.org/forum/general-chess-discussion/how-do-uscf-rating-floors-work")[How US Chess rating floors work]
- #link("https://www.fanduel.com/beginner-contests")[FanDuel beginner contests]
- #link("https://www.4for4.com/betting/fanduel-faceoff")[FanDuel Faceoff review]
- #link("https://www.chess.com/legal/community")[Chess.com Community Policy]
- #link("https://www.indiacode.nic.in/bitstream/123456789/22148/1/a2025-32.pdf")[India: Online Gaming Act, 2025]
- #link("https://www.gamblingcommission.gov.uk/licensees-and-businesses/guide/skill-with-prizes-swps")[UK Gambling Commission: skill with prizes]
- #link("https://github.com/lichess-org/lila/")[Lichess server code (lila)]
- #link("https://www.geocomply.com/industries/gaming")[GeoComply: gaming]
- #link("https://tabapay.com/industries/gaming")[TabaPay: gaming payments]
