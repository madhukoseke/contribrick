#!/bin/bash
# Makes the App Store build. docs/RELEASING.md explains when to use it.
#
#   ios/release.sh           test, build, sign and check. Uploads nothing.
#   ios/release.sh upload    send the build that the last run checked to App Store Connect, and tag it
#   ios/release.sh bump 1.3  set the version and raise the build number by one
#   ios/release.sh bump      raise only the build number, for a rejected version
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

if [[ ${1:-} == bump ]]; then
  new=${2:-$version}
  [[ $# -le 2 && $new =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail "use a version like 1.3 or 1.3.1"
  [[ $(printf '%s\n' "$version" "$new" | sort -V | tail -1) == "$new" ]] || fail "$new is lower than $version"
  sed -i '' -e "s/MARKETING_VERSION = .*;/MARKETING_VERSION = $new;/" \
    -e "s/CURRENT_PROJECT_VERSION = .*;/CURRENT_PROJECT_VERSION = $((build + 1));/" Contribrick.xcodeproj/project.pbxproj
  echo "$version ($build) is now $(setting MARKETING_VERSION) ($(setting CURRENT_PROJECT_VERSION)). Nothing is committed."
  exit
fi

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
  # The tag records what Apple has, so nobody has to write it down. It also stops a second upload.
  tag="ios-$version-$build"
  commit=$(git rev-parse origin/main)
  tagged=$(git ls-remote --tags origin "refs/tags/$tag") || fail "can't reach GitHub to check for the tag $tag"
  [[ -z $tagged ]] || fail "$version ($build) was already uploaded. Run ios/release.sh bump"
  export_archive upload
  echo "Uploaded $version ($build). Apple still has to process it."
  { git tag -f -a "$tag" -m "Uploaded $version ($build) to App Store Connect" "$commit" >/dev/null \
    && git push -q origin "refs/tags/$tag" && echo "Tagged $tag"; } \
    || echo "warning: the upload worked but the tag didn't. Run: git push origin refs/tags/$tag" >&2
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
