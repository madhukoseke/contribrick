#!/bin/bash
# Makes the App Store build. docs/RELEASING.md explains when to use it.
#
#   ios/release.sh           test, build, sign and check. Uploads nothing.
#   ios/release.sh upload    send the build that the last run checked to App Store Connect
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}

fail() { echo "error: $*" >&2; exit 1; }

# Both configurations have to agree, so exactly one value may come back.
setting() {
  local values
  values=$(sed -n "s/^.*$1 = \(.*\);/\1/p" Contribrick.xcodeproj/project.pbxproj | sort -u)
  [[ $values =~ ^[0-9.]+$ ]] || fail "Debug and Release disagree about $1"
  echo "$values"
}
version=$(setting MARKETING_VERSION)
build=$(setting CURRENT_PROJECT_VERSION)
team=$(sed -n 's/^DEVELOPMENT_TEAM *= *//p' Config/Local.xcconfig 2>/dev/null || true)
[[ -n $team ]] || fail "set DEVELOPMENT_TEAM in ios/Config/Local.xcconfig. See Config/Base.xcconfig"

out="build/$version-$build" # Git ignores build/
archive="$out/Contribrick.xcarchive"

# Signs the archive. The first argument is "export" to keep it here or "upload" to send it.
export_archive() {
  cat > "$out/$1.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>$1</string>
<key>teamID</key><string>$team</string>
<key>signingStyle</key><string>automatic</string>
<key>uploadSymbols</key><true/>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
  xcodebuild -exportArchive -archivePath "$archive" -exportPath "$out/$1" \
    -exportOptionsPlist "$out/$1.plist" -allowProvisioningUpdates > "$out/$1.log" 2>&1 \
    || { tail -20 "$out/$1.log"; fail "the $1 failed. Full log: ios/$out/$1.log"; }
}

if [[ ${1:-} == upload ]]; then
  [[ -f $out/checked ]] || fail "run ios/release.sh first, with nothing uncommitted in ios/"
  git fetch -q origin main
  [[ $(cat "$out/checked") == $(git rev-parse origin/main:ios) ]] \
    || fail "the checked build doesn't match ios/ on main. Merge first, then run ios/release.sh again"
  export_archive upload
  echo "Uploaded $version ($build). Apple still has to process it."
  exit
fi
[[ $# -eq 0 ]] || fail "unknown option: $1"

rm -rf "$out"
mkdir -p "$out"
echo "Testing the rules and building $version ($build)"
(cd GameCore && swift test -c release -Xswiftc -enable-testing) > "$out/tests.log" 2>&1 &
tests=$!
trap 'kill $tests 2>/dev/null || true' EXIT
xcodebuild archive -project Contribrick.xcodeproj -scheme Contribrick -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData -archivePath "$archive" \
  CODE_SIGNING_ALLOWED=NO > "$out/archive.log" 2>&1 \
  || { tail -20 "$out/archive.log"; fail "the build failed. Full log: ios/$out/archive.log"; }
wait $tests || { grep -E '✘|error:' "$out/tests.log" | head -20; fail "tests failed. Full log: ios/$out/tests.log"; }

echo "Signing"
export_archive export
unzip -q "$out/export/Contribrick.ipa" -d "$out/ipa"
app="$out/ipa/Payload/Contribrick.app"
codesign --verify --strict "$app"
# Captured first: with pipefail, `grep -q` can close the pipe early and look like a failure.
rights=$(codesign -d --entitlements - --xml "$app" 2>/dev/null | plutil -convert json -o - -)
[[ $rights == *'"get-task-allow":false'* ]] || fail "this is a development build, not a store build"
value() { plutil -extract "$1" raw "$app/Info.plist"; }
[[ $(value CFBundleShortVersionString) == "$version" && $(value CFBundleVersion) == "$build" ]] \
  || fail "the app says $(value CFBundleShortVersionString) ($(value CFBundleVersion))"
[[ -n $(value GitHubClientID) ]] || fail "the GitHub client ID is missing, so sign-in would be hidden"

if [[ -z $(git status --porcelain -- .) ]]; then
  git rev-parse HEAD:ios > "$out/checked"
  echo "Ready: $version ($build). Once this is on main, send it with: ios/release.sh upload"
else
  echo "Good: $version ($build). ios/ has uncommitted changes, so this one can't be uploaded."
fi
