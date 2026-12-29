#!/bin/bash
# Takes the App Store screenshots in a temporary simulator, with the game playing itself.
# They go straight into docs/app-store/screenshots. Look at them, and use Git to keep or undo each one.
#
#   ios/screenshots.sh        all six
#   ios/screenshots.sh 2 6    only these
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
fail() { echo "error: $*" >&2; exit 1; }

names=(1-gameplay 2-daily-board 3-last-bricks 4-result 5-share-card 6-past-boards)
only=" ${*:-1 2 3 4 5 6} "
[[ $only =~ ^[\ 1-6]+$ ]] || fail "use numbers from 1 to 6"
wants() { [[ $only == *" $1 "* ]]; }
command -v ffmpeg >/dev/null || fail "install ffmpeg first: brew install ffmpeg"
out=../docs/app-store/screenshots
id=io.github.madhukoseke.contribrick
log=build/screenshots.log
new=build/screenshots
rm -rf "$new"
mkdir -p "$new"

echo "Building"
xcodebuild build -project Contribrick.xcodeproj -scheme Contribrick -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO PRODUCT_BUNDLE_IDENTIFIER=$id > "$log" 2>&1 \
  || { tail -20 "$log"; fail "the build failed. Full log: ios/$log"; }

phone=$(xcrun simctl create "Contribrick screenshots" "iPhone 18 Pro")
trap 'xcrun simctl shutdown $phone >/dev/null 2>&1 || true; xcrun simctl delete $phone' EXIT
trap 'exit 1' INT TERM
xcrun simctl boot "$phone"
xcrun simctl bootstatus "$phone" -b >/dev/null
xcrun simctl ui "$phone" appearance dark
xcrun simctl status_bar "$phone" override --time 9:41 --batteryState discharging --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 --dataNetwork wifi
xcrun simctl install "$phone" build/DerivedData/Build/Products/Debug-iphonesimulator/Contribrick.app
data=$(xcrun simctl get_app_container "$phone" $id data)

picture() { xcrun simctl io "$phone" screenshot "$new/raw.png" >/dev/null 2>&1; }
# Opens the app and waits until it draws something. An empty screen makes a much smaller file.
open_app() {
  xcrun simctl launch --terminate-running-process "$phone" $id -hasPlayed YES -hasPulled YES "$@" >/dev/null
  local i
  for ((i = 0; i < 60; i++)); do
    sleep 1
    picture
    (($(stat -f %z "$new/raw.png") > 120000)) && return
  done
  fail "the app showed nothing for a minute"
}
snap() {
  local file="$new/${names[$1 - 1]}.png"
  picture
  # The App Store does not accept transparency.
  ffmpeg -v error -y -i "$new/raw.png" -pix_fmt rgb24 "$file"
  [[ $(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixel/{printf "%s ", $2}') == "1206 2622 " ]] \
    || fail "$file has the wrong size"
  echo "Took ${file##*/}"
}

# Boards 26 and 29 leave board 23 unplayed.
if wants 2; then open_app -day 23; sleep 3; snap 2; fi
if wants 6; then open_app -day 23 -past; sleep 3; snap 6; fi
if wants 1; then open_app -day 26 -daily -demo 14; snap 1; fi
if wants 3; then open_app -day 29 -daily -demo end; snap 3; fi
if wants 4 || wants 5; then
  open_app -day 23 -daily -demo end
  for ((i = 0; i < 60; i++)); do
    grep -q '"stars"' "$data/Library/Application Support/daily.json" 2>/dev/null && break
    sleep 2
  done
  ((i < 60)) || fail "the demo game didn't finish in two minutes"
  sleep 8
  if wants 4; then snap 4; fi
  if wants 5; then open_app -day 23 -share; sleep 5; snap 5; fi
fi
rm "$new/raw.png"
mv "$new"/*.png "$out"/
echo "Check them in docs/app-store/screenshots before you commit"
