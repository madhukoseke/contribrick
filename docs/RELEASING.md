# Releasing the iPhone app

Version 1.1 (4) was released on December 27, 2026, the day it was submitted. Version 1.2 (5) was uploaded on December 28 and has not been submitted yet. The project is still set to 1.2 (5), so raise the build number before another upload.

Version 1.0 (3) was released on December 26. It went to App Review on December 22, and Apple asked for more information the same day. The answers and a screen recording went back on December 24 with the same build.

## Pick the version

Both numbers are in `ios/Contribrick.xcodeproj`, once for Debug and once for Release.

| What happened | Version (`MARKETING_VERSION`) | Build (`CURRENT_PROJECT_VERSION`) |
|---|---|---|
| Apple approved 1.2 | 1.2.1 for fixes, 1.3 for something new | 6 |
| Apple rejected a version and it needs a code change | Keep it | One more than the last upload |
| Any upload after that | Higher than the approved one | One more than the last upload |

Apple never accepts the same build number twice for a version, even if the first one was rejected.

## Before you build

- [ ] Look at "Before the next build" in [the tech debt list](TECH_DEBT.md).
- [ ] If games play out differently now, follow "Changing the rules" in [the design](DESIGN.md).
- [ ] If a screen in the App Store screenshots changed, take them again.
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

This sends that same build to App Store Connect, and refuses if `ios/` differs from `main`. If it fails with "Failed to Use Accounts", sign in to your Apple account again in Xcode's settings and run it again. There is no need to rebuild. Processing took 8 to 18 minutes for build 3. After that, the "Internal" TestFlight group gets it automatically.

## Before you submit

- [ ] Install the build from TestFlight and play a daily board. For an update, install it over the old version and check that your scores are still there.
- [ ] Open **Play your GitHub graph**. Sign out and back in if sign-in changed.
- [ ] If drawing changed, run the speed test. See "Is SpriteKit fast enough?" in [the design](DESIGN.md).
- [ ] In App Store Connect, attach the build, write "What's New", and compare the text and links with [the listing](app-store/listing.md).
- [ ] Click **Add for Review**, then **Submit for Review**.

Releases are manual: after approval, someone has to click **Release This Version**.

## If Apple rejects it

Read the message under **App Review** in App Store Connect.

- **A question, or a problem with the text or screenshots:** no new build. Send your answer with **Reply to App Review** first, because replies close once you resubmit. Then edit the version page, click **Update Review**, and click **Resubmit to App Review**. You can edit each item only once before resubmitting, so get everything ready first. [The notes for App Review](app-store/listing.md#notes-for-app-review) hold the answers from last time.
- **A code change:** upload the next build, attach it on the version page in place of the old one, and submit again.
