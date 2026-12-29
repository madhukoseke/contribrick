#!/bin/bash
# Builds the release version and installs it on your iPhone. Scores on the phone stay.
#
#   ios/phone.sh                  use the one paired iPhone
#   ios/phone.sh "iPhone 13 Pro"  pick one, by its name or model
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}
fail() { echo "error: $*" >&2; exit 1; }

grep -q '^DEVELOPMENT_TEAM *= *[^ ]' Config/Local.xcconfig 2>/dev/null \
  || fail "set DEVELOPMENT_TEAM in ios/Config/Local.xcconfig. See Config/Base.xcconfig"
mkdir -p build
list=$(mktemp)
trap 'rm -f "$list"' EXIT
xcrun devicectl list devices --json-output "$list" >/dev/null || fail "can't list devices"
phone=$(python3 -I - "$list" "${1:-}" <<'PY'
import json, sys
wanted = sys.argv[2].lower()
found = []
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    hardware, name = d.get("hardwareProperties", {}), d.get("deviceProperties", {}).get("name", "")
    model = hardware.get("marketingName", "")
    if hardware.get("reality") != "physical" or hardware.get("deviceType") != "iPhone": continue
    if d.get("connectionProperties", {}).get("pairingState") != "paired": continue
    if not wanted or wanted in (name.lower(), model.lower()): found.append((d["identifier"], model))
if len(found) != 1:
    names = ", ".join(model for _, model in found) or "none"
    sys.exit(f"error: expected one paired iPhone, found: {names}. Connect it, or give its name or model")
print("\t".join(found[0]))
PY
)
id=${phone%%$'\t'*}

echo "Building for ${phone#*$'\t'}"
xcodebuild build -project Contribrick.xcodeproj -scheme Contribrick -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData -allowProvisioningUpdates \
  > build/phone.log 2>&1 || { tail -20 build/phone.log; fail "the build failed. Full log: ios/build/phone.log"; }
app=build/DerivedData/Build/Products/Release-iphoneos/Contribrick.app
value() { plutil -extract "$1" raw "$app/Info.plist"; }

xcrun devicectl device install app --device "$id" "$app" > build/install.log 2>&1 \
  || { tail -5 build/install.log; fail "the install failed. Is the iPhone nearby and unlocked?"; }
echo "Installed $(value CFBundleShortVersionString) ($(value CFBundleVersion))"
xcrun devicectl device process launch --device "$id" "$(value CFBundleIdentifier)" > build/launch.log 2>&1 \
  || echo "It didn't open by itself, probably because the iPhone is locked. Open it by hand."
