# Device and screen security

Money games run only in the Android app. Android is the only platform where the app can both block capture and verify the device.

## Platforms

| Platform | Block capture? | Decision |
| --- | --- | --- |
| Android | Yes (`FLAG_SECURE`) | Supported |
| Web | No | Free play only, if ever |
| iPhone | Detect only | Not at launch |
| Mac | No reliable method since macOS 15 | Not offered |
| Windows | Yes (`WDA_EXCLUDEFROMCAPTURE`) | Not at launch |

## In-app protections

1. `FLAG_SECURE` on every game screen: blocks screenshots, recording, casting. Circle to Search and Gemini screen features should see black. Unconfirmed by Google: test on a Pixel before launch.
2. `setHideOverlayWindows(true)` (Android 12+): hides apps drawing over the board.
3. Play Integrity API: run fresh at match start and before every withdrawal. Require `MEETS_DEVICE_INTEGRITY`. The basic verdict still passes rooted phones, so it is not enough. The server verifies the token. Never cache verdicts.
4. Log every app-leave during a game; pass to anti-cheat.

Screen blocking does not stop a second device pointed at the board. Move analysis covers that.

## Install route

- Play Console "device checks" hides the listing from rooted phones and emulators. Covers Play installs only.
- Google Play does not currently list real-money skill games. Pilots in India and Mexico ended. Play accepts only licensed, Google-approved gambling apps in a set country list.
- Routes: (a) gambling licence + Google Play, or (b) direct download / another store (e.g. Samsung Galaxy Store), where only the in-app check protects.

## Testing checklist

- [ ] FLAG_SECURE blocks Gemini and Circle to Search on a Pixel
- [ ] Rooted phone and emulator fail the device check
- [ ] Overlay app cannot draw over the board on Android 12+
- [ ] Withdrawal blocked on failed check
