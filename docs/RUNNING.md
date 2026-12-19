# Running the practice build

Version 0.2 is practice mode only: no money, no accounts, no payments. Every game is free: no entry fee, no prize.

## What it does

- Server-authoritative chess: the server validates every move, runs the clocks (1, 3, 5, 10, 15 or 30 minutes) and decides every result.
- Free game modes:
  - **Computer**: easy, medium or hard, playing white, black or random. The computer is a small search written for this project (`server/src/bot.ts`), not Stockfish.
  - **Quick game**: paired with anyone searching with the same time control.
  - **Friend**: one player creates a 6-character code, the other joins with it. Meant for "one free game before we play for a prize".
- Draw offers, resign, rematch (colours swap), promotion to any piece.
- Reconnect: a phone that drops takes back its seat with the token from `hello` (within 10 minutes). The clock keeps running meanwhile (recommended disconnect rule, not yet decided).
- Older clients that send `find` without a mode still get the 0.1 behaviour: a human within 4 seconds, else the easy computer.
- Android app (still the 0.1 design): board, clocks, resign. Sets `FLAG_SECURE` (blocks screenshots and recording) and hides overlays on Android 12+. Tells the server when the player leaves the app mid-game.

## Not built yet

Accounts and ID checks, Play Integrity check, prize ratings and beginner area, money ledger, payments, Stockfish and Maia-2 analysis, review dashboard, `wss://`. The app uses cleartext `ws://` over USB for development only.

## Run

1. Server: `cd server && npm install && npm start` (port 8080). Tests: `npm test` (17 checks, including the computer's strength and the Glicko-2 worked example). Practice ratings are saved in `server/data/ratings.json` (set `RATINGS_FILE` to move it).
2. Phone: enable Developer options and USB debugging, connect by USB, accept the prompt.
3. `scripts/install.sh` builds the APK, installs it, links port 8080 with `adb reverse` and opens the app.

Open the app on two phones (or one phone and an emulator) at the same time to play a human.

## Testing the screen block

With `FLAG_SECURE` on, a screenshot or screen recording shows black or is refused. To test Gemini and Circle to Search on a Pixel, open the game and try both. Record the result in `DECISIONS.md` item 11.

## iPhone practice build (ios/)

A SwiftUI version of the practice game: three tabs (Play, Games, Settings), all three free modes, a 2D board (pieces modelled in code with SceneKit and drawn as images), practice ratings, and sounds. Styling copies CraftLink's shadcn look (stone greys, walnut brown, Geist font). Money play stays Android only, because iPhone apps cannot block screenshots or recording; the iPhone build only detects recording and hides the board.

- Generate and build: `cd ios && xcodegen generate`, then `xcodebuild -project ChessApp.xcodeproj -scheme ChessApp -destination 'id=<device UDID>' -derivedDataPath build -allowProvisioningUpdates build`.
- Install: `xcrun devicectl device install app --device <device id> build/Build/Products/Debug-iphoneos/ChessApp.app`.
- The iPhone reaches the server over the network, not adb. Set the Mac's address in Settings → Game server (default `ws://172.20.10.3:8080`). The phone must be on the same network as the Mac.
- Simulator launch arguments for testing and screenshots: `-serverURL ws://127.0.0.1:8080`, `-tab play|games|settings`, `-route computer|online|friend`, `-autoComputer w|b`, `-autoLevel easy|medium|hard`, `-autoMinutes 1`, `-autoMoves e2e4,g1f3`.
- Sounds are made by `python3 ios/tools/make_sounds.py` (no recorded or third-party audio). They follow the phone's silent switch.
- App icon: the lit King on dark stone (`ios/ChessApp/Assets.xcassets/AppIcon.appiconset`), rendered from our own piece model. Debug builds redraw logo drafts with `-renderLogos all` (saved to the app's Documents/logos).
- Practice rating: the phone makes a random key on first launch and sends it to the server, which keeps the rating under it. Uninstalling the app loses the key, unless the player signs in with Google.
- Google sign-in (optional; playing without it still works). The server checks Google's ID token itself (signature, issuer, expiry, our client id) and gives the phone its own 30-day session token, kept in the iPhone Keychain. On first sign-in the phone's rating moves to the account. Accounts and sessions are saved in `server/data/accounts.json` (Google id, name, verified email; session tokens stored only as SHA-256 hashes).
  - Setup: in Google Cloud Console create an OAuth client of type iOS for bundle id `app.chess.practice.ios`. Put its client id in `ios/project.yml` (`GOOGLE_CLIENT_ID`, and the reversed form in `GOOGLE_REVERSED_CLIENT_ID`), and in `server/.env` as `GOOGLE_CLIENT_IDS` (see `server/.env.example`). Until then the button says sign-in isn't set up.
- Uses cleartext `ws://` (App Transport Security disabled) for development only.
