# Releasing the iPhone app

Four scripts do the repetitive parts. Each one explains itself at the top of the file.

| Script | What it does |
|---|---|
| `ios/release.sh` | Raises the version, makes and checks the store build, uploads it, and tags it |
| `ios/phone.sh` | Builds the app and installs it on your iPhone |
| `ios/screenshots.sh` | Takes the App Store screenshots |
| `ios/review-video.sh` | Prepares the screen recording for App Review |

Every upload gets a Git tag, such as `ios-1.3-6` for version 1.3, build 6. To see what Apple has, run `git ls-remote --tags origin 'ios-*'`. Tags start after 1.2 (5), which was uploaded on December 28, 2026. App Store Connect shows which version is live.

## Pick the version

```bash
ios/release.sh bump 1.3
```

This sets the version and raises the build number by one, for Debug and Release. Without a version, it raises only the build number.

| What happened | Run |
|---|---|
| Apple approved 1.2 | `bump 1.2.1` for fixes, `bump 1.3` for something new |
| Apple rejected a version and it needs a code change | `bump` |

Apple never accepts the same build number twice for a version, even if the first one was rejected.

## Before you build

- [ ] Look at "Before the next build" in [the tech debt list](TECH_DEBT.md).
- [ ] If games play out differently now, follow "Changing the rules" in [the design](DESIGN.md).
- [ ] If a screen in the App Store screenshots changed, take them again with `ios/screenshots.sh`. Add numbers to take only some, like `ios/screenshots.sh 2 6`. Look at each one before you commit it.
- [ ] Try the app on your iPhone with `ios/phone.sh`.
- [ ] If the app stores or sends anything new, update `privacy.html` first, then the App Privacy answers in App Store Connect.
- [ ] Merge into `main` with every check green.

## Build and upload

This needs a Mac with Xcode 27.2 and your team ID in `ios/Config/Local.xcconfig`.

```bash
ios/release.sh
```

It runs the tests, builds and signs the app, and checks the result. It uploads nothing. Then:

```bash
ios/release.sh upload
```

This sends that same build to App Store Connect, and refuses if `ios/` differs from `main` or that build was already uploaded. Then it tags the commit. If it fails with "Failed to Use Accounts", sign in to your Apple account again in Xcode's settings and run it again. There is no need to rebuild. Processing took 8 to 18 minutes for build 3. After that, the "Internal" TestFlight group gets it automatically.

## Before you submit

- [ ] Install the build from TestFlight and play a daily board. For an update, install it over the old version and check that your scores are still there.
- [ ] Open **Play your GitHub graph**. Sign out and back in if sign-in changed.
- [ ] If drawing changed, run the speed test. See "Is SpriteKit fast enough?" in [the design](DESIGN.md).
- [ ] In App Store Connect, attach the build, write "What's New", and compare the text and links with [the listing](app-store/listing.md).
- [ ] Record the review video on a real iPhone, then cover private details and shrink it:

  ```bash
  ios/review-video.sh recording.mov 67.2-69.8:90,955,600,75
  ```

  The script explains how to find the time and place of each area. **Look at every picture it saves, then watch the whole video.** It covers only what you point at, so it can't tell you if something was missed.
- [ ] Click **Add for Review**, then **Submit for Review**.

Releases are manual: after approval, someone has to click **Release This Version**.

## If Apple rejects it

Read the message under **App Review** in App Store Connect.

- **A question, or a problem with the text or screenshots:** no new build. Send your answer with **Reply to App Review** first, because replies close once you resubmit. Then edit the version page, click **Update Review**, and click **Resubmit to App Review**. You can edit each item only once before resubmitting, so get everything ready first. [The notes for App Review](app-store/listing.md#notes-for-app-review) hold the answers from last time.
- **A code change:** upload the next build, attach it on the version page in place of the old one, and submit again.
