#!/bin/bash
# Builds "build/Contribrick Notch.app" for this Mac. It is signed for local use only.
#   ./build-app.sh          release build
#   ./build-app.sh debug    adds -demo, which plays by itself
set -euo pipefail
cd "$(dirname "$0")"

# The command line tools alone can't build the app's macros.
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

configuration="${1:-release}"
swift build -c "$configuration"
binary="$(swift build -c "$configuration" --show-bin-path)/ContribrickNotch"

app="build/Contribrick Notch.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Fonts"
cp "$binary" "$app/Contents/MacOS/"
cp Resources/Info.plist "$app/Contents/"
cp ../ios/App/Fonts/*.ttf "$app/Contents/Resources/Fonts/"
codesign --force --sign - "$app"
echo "Built mac/$app"
