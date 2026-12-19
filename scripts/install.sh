#!/usr/bin/env bash
# Installs the practice app on the connected Android phone and links it to the
# game server running on this Mac over USB (adb reverse).
set -euo pipefail
cd "$(dirname "$0")/.."
ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
(cd android && ./gradlew assembleDebug -q)
"$ADB" install -r android/app/build/outputs/apk/debug/app-debug.apk
"$ADB" reverse tcp:8080 tcp:8080
"$ADB" shell am start -n app.chess.practice/app.chess.MainActivity
echo "Installed. Make sure the server is running: (cd server && npm start)"
