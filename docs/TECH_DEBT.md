# Tech debt

What we know is weak, why it matters, and when to fix it. Checked against the code on December 22, 2026, with version 1.0 waiting for review.

Impact, risk and effort go from 1 (low) to 5 (high). Priority is (impact + risk) × (6 − effort), so cheap fixes to risky things come first. When you fix something, delete its row and its notes.

| # | What | Where | Impact | Risk | Effort | Priority | When |
|---|---|---|---|---|---|---|---|
| 1 | Score files can't gain a field | Rules | 3 | 5 | 2 | 32 | Guarded now, fix with the first new field |
| 2 | CI never builds the release version | CI | 3 | 3 | 1 | 30 | Next update |
| 3 | Not tried on an iPhone Duo or a 60 Hz iPhone | App | 3 | 4 | 2 | 28 | Before the next build |
| 4 | Broken code can be merged into `main` | GitHub | 2 | 3 | 1 | 25 | Any time |
| 5 | CI needs two scarce Mac runners | CI | 3 | 2 | 1 | 25 | Next update |
| 6 | The app doesn't show its version or a support link | App | 3 | 2 | 1 | 25 | Next update |
| 7 | The app itself has no tests | App | 4 | 4 | 3 | 24 | Start with the next update |
| 8 | Abandoned daily tries are kept forever | Rules | 2 | 3 | 2 | 20 | Next update |
| 9 | Checked daily luck ends in 2029 | Rules | 1 | 2 | 1 | 15 | By mid-2029 |
| 10 | `RESUME.md` is out of date | Docs | 2 | 1 | 1 | 15 | Any time |
| 11 | A failed token renewal signs the player out | App | 2 | 2 | 3 | 12 | Later |
| 12 | Text doesn't grow, and some motion can't be reduced | App | 3 | 3 | 4 | 12 | Later |
| 13 | The web game depends on one outside service | Web | 2 | 4 | 4 | 12 | Later |
| 14 | The web test never opens a browser | Web | 2 | 2 | 3 | 12 | Later |
| 15 | Sound can stay off after iOS resets audio | App | 1 | 2 | 2 | 12 | Later |

## Before the next build

**1. Score files can't gain a field.** `DailyLog` and `HighScores` use Swift's automatic decoding, which fails if a field is missing. Add one field, and every file from version 1.0 stops decoding. `SavedFile` then sets it aside as damaged, and the player's scores vanish from the app.

`SavedFilesTests` now fails if that is about to happen. The fix, once a new field is needed: write `init(from:)` and read the field with `decodeIfPresent`.

**3. Not tried on an iPhone Duo or a 60 Hz iPhone.** The speed test passed on an iPhone 13 Pro, which runs at 120 Hz. iPhone Duo can run the app, but nobody has looked at it closed, half open or open. Xcode's simulator covers the Duo's layout. The 60 Hz speed test needs a real phone, such as an iPhone 16.

## With the next update

**2. CI never builds the release version.** It makes a debug build for the simulator. Code inside `#if DEBUG` can hide a mistake that only breaks the store build. Add `-configuration Release` as a second build. Until then, `ios/release.sh` catches it before an upload.

**4. Broken code can be merged into `main`.** The branch isn't protected, and every push to it publishes the website. In GitHub's settings, require the `build-and-test` check. Leave the iOS checks optional: they don't run on every pull request, and GitHub would wait for them forever.

**5. CI needs two scarce Mac runners.** `rules-macos` and `app` each wait for their own. On December 22, one run failed because GitHub never found a Mac for it. Run both steps in one job.

**6. The app doesn't show its version or a support link.** Bug reports arrive as GitHub issues, and nobody can tell which build they are about. Put both next to the privacy link on the home screen.

**7. The app itself has no tests.** The rules and the GitHub client are well covered. Everything in `ios/App/` is checked by hand. Start with the parts that can lose something: `SavedFile`, then `GraphStore` signing in and out, then `GameSession` saving a scored try.

**8. Abandoned daily tries are kept forever.** `DailyLog.unfinished` drops a try only when it is finished, and the whole file is written again whenever a scored try starts, pauses, loses a ball or ends. On a Mac, 30 abandoned tries of 40 seconds each came to 1.7 MB and 56 ms per save. At 120 Hz, a frame has 8 ms. Drop tries older than a few days, and any made under old rules.

## Later

**9. Checked daily luck ends in 2029.** `DailyLuck.swift` covers boards up to November 30, 2029. Later boards still work (the first 20,000 build fine), but nobody has checked that they are fair. The note in that file says how to add more. The number in `boardsNeverChange` changes when you do, so first make sure the days already out kept their letters.

**10. `RESUME.md` is out of date.** It covers the web game up to December 13 and repeats the README. Move what is still useful and delete it.

**11. A failed token renewal signs the player out.** GitHub's renewal token works once. If the reply gets lost, or the keychain can't save it, the player has to sign in again. Their walls and scores stay. Renewal is tested against made-up replies only.

**12. Text doesn't grow, and some motion can't be reduced.** The pixel fonts use fixed sizes, so the iPhone's text size setting does nothing. The playfield respects Reduce Motion, but the stars on the result screen don't. The app is also in English only.

**13. The web game depends on one outside service.** `github-contributions-api.jogruber.de` reads GitHub for us. If it goes away, players need their own GitHub token or the demo graph. The iPhone app doesn't use it.

**14. The web test never opens a browser.** `tests/smoke.js` runs the game against a pretend page, so it can't notice broken layout, drawing, touch or sound.

**15. Sound can stay off after iOS resets audio.** This is rare. `SoundPlayer` doesn't listen for `mediaServicesWereResetNotification`, after which Apple says to rebuild the audio engine. Restarting the app should bring the sound back.

## Looks like debt, but isn't

- **The web and iPhone games have different rules.** That is on purpose. See [the design](DESIGN.md).
- **Scoring a daily try replays the whole game.** An 82-second game takes about 6 ms on a Mac.
- **`Game.swift` is long.** It is one state machine, it is well tested, and splitting it would risk changing how old replays play out.
- **`-speedtest` ships in the store build.** It has to run in a release build to mean anything, and players can't start it.
