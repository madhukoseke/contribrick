# Contribrick

Two games in one public repo, with different rules on purpose:

- **Web:** plain JS in `js/`, bundled by `build.py` into one HTML file. Live on GitHub Pages.
- **iPhone:** Swift in `ios/`. Live on the App Store.

Read before changing: [design](docs/DESIGN.md), [releasing](docs/RELEASING.md), [tech debt](docs/TECH_DEBT.md), [App Store listing](docs/app-store/listing.md).

## Commands

```bash
python3 build.py && node tests/smoke.js                                  # web: build and test
(cd ios/GameCore && swift test -c release -Xswiftc -enable-testing)      # iPhone rules
xcodebuild build -project ios/Contribrick.xcodeproj -scheme Contribrick \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO  # iPhone app
ios/release.sh                                                           # store build, uploads nothing
```

If `xcodebuild` can't find Xcode, set `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

## Don't break these

- **Daily boards that are already out never change.** People have shared scores on them.
- **Changing how iPhone games play out** needs the steps under "Changing the rules" in the design.
- **A new field in a saved file** needs `init(from:)` with `decodeIfPresent`, or players lose their scores.
- **`GameCore` stays plain Swift** and gives the same results on Linux and macOS.
- **If the game stores or sends anything new,** update `privacy.html` first.
- **Never commit** `ios/Config/Local.xcconfig`, tokens or API keys.
- **The website publishes only when files listed in `pages.yml` change.** Add new site files there.

## Shipping

- Branch from the latest `origin/main`: `feat/`, `fix/`, `docs/`, `chore/`, or `ios/` for app work.
- Pull request titles look like `feat(ios): share the daily result as a picture`. They become the commit on `main`, so squash merge.
- `main` requires `build-and-test` and `ios-ok`. If `ios-ok` fails because GitHub never found a Mac ("not acquired by Runner"), rerun the failed jobs. Don't change code for it.
- Put App Store text, notes and screenshots in the pull request for the version they belong to.

**"Ship it"** from the user means: commit, push, open the pull request, turn on Auto-fix, and squash merge once the required checks pass. It never covers uploading a build, submitting to App Review or releasing. Each of those needs its own yes.
