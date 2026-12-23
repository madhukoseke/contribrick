# Releasing the iPhone app

`main` is ready for build 4. Version 1.0 (3) was sent to App Review on December 22, 2026.

## Pick the version

Both numbers are in `ios/Contribrick.xcodeproj`, once for Debug and once for Release.

| What happened | Version (`MARKETING_VERSION`) | Build (`CURRENT_PROJECT_VERSION`) |
|---|---|---|
| Apple rejected 1.0 and it needs a code change | Keep 1.0 | 4 |
| Apple approved 1.0 | 1.0.1 for fixes, 1.1 for something new | 4 |
| Any upload after that | Higher than the approved one | One more than the last upload |

Apple never accepts the same build number twice for a version, even if the first one was rejected.

## Before you build

- [ ] Look at "Before the next build" in [the tech debt list](TECH_DEBT.md).
- [ ] If games play out differently now, follow "Changing the rules" in [the design](DESIGN.md).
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

This sends that same build to App Store Connect, and refuses if `ios/` differs from `main`. Processing took 8 to 18 minutes for build 3. After that, the "Internal" TestFlight group gets it automatically.

## Before you submit

- [ ] Install the build from TestFlight and play a daily board. For an update, install it over the old version and check that your scores are still there.
- [ ] Open **Your graph**. Sign out and back in if sign-in changed.
- [ ] If drawing changed, run the speed test. See "Is SpriteKit fast enough?" in [the design](DESIGN.md).
- [ ] In App Store Connect, attach the build, write "What's New", and compare the text with [the listing](app-store/listing.md).
- [ ] Click **Add for Review**, then **Submit for Review**.

Releases are manual: after approval, someone has to click **Release This Version**.

## If Apple rejects it

Read the message under **App Review** in App Store Connect. A question, or a problem with the text or screenshots, usually needs a reply or an edit, not a new build. For a code change, upload the next build, attach it on the version page in place of the old one, and submit again.
