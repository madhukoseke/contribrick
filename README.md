# Contribrick

**Build more. Play more.**

![Contribrick: a contribution graph as a wall of bricks](assets/og.png)

A retro arcade brick breaker where the bricks are your GitHub contribution graph. Enter any username, and every year of their history becomes a campaign: one level per quarter, plus a boss level made of that year's strongest weeks. Busier days make tougher bricks.

**▶ Play it now: https://madhukoseke.github.io/contribrick/**

**Get the iPhone app: [Contribrick on the App Store](https://apps.apple.com/app/contribrick/id6850547613)** (free, iOS 26 or later)

The whole game ships as one self-contained HTML file (~170 KB, with CSS, JS and pixel fonts inlined). It has no runtime dependencies.

## Features

- **Your graph is the level.** Each contribution cell is a brick. Its color level (1–4) sets how many hits it takes, and your best day of the quarter is a gold brick.
- **Campaign per year.** Each year has Q1–Q4 levels and a "Best of YEAR" boss. The first playable quarter of every year is open, the rest unlock in order, and the boss unlocks once all four quarters are cleared. Progress is saved locally.
- **Power-ups**, with light git puns:
  - **Multiball**: splits the ball
  - **Fireball**: pierces straight through bricks
  - **Wide paddle**
  - **Extra life** (up to 7)
- **Combos.** Quick consecutive breaks raise a score multiplier up to ×5.
- **Stars.** Clearing a level without losing a life earns 3 stars. Local top-8 high scores.
- **Arcade feel.** Particles, screen shake, slow-mo on the last brick, a chiptune soundtrack and pentatonic brick notes (WebAudio), an optional CRT effect, and custom 5×7 pixel fonts.
- **Themes.** Phosphor green, Halloween, Winter, Neon and Amber CRT.
- **Works offline.** A deterministic demo graph seeded from the username, for when the network or API is unavailable.
- **Accessible.** Keyboard, mouse and touch support, visible focus rings, and respect for `prefers-reduced-motion`.

## Quick start

```bash
python3 build.py                  # bundle -> Contribrick.html
python3 -m http.server 8791       # serve the folder
open http://127.0.0.1:8791/Contribrick.html
```

Deep links:

- `Contribrick.html?user=torvalds` loads a user straight away
- `Contribrick.html?user=rubber-duck&demo` uses the offline demo graph

## iPhone app

[Contribrick is on the App Store](https://apps.apple.com/app/contribrick/id6850547613), free, for iPhones with iOS 26 or later. It is a native version, built in `ios/`, with its own twist: your rest days charge a "pull" that brings the ball back to you. There is a new Daily Board every day, the same wall for everyone, with one scored try and a result to share. Read [the design](docs/DESIGN.md) and [the resources](docs/RESOURCES.md) behind it, [how to release it](docs/RELEASING.md), and [what still needs work](docs/TECH_DEBT.md).

To build it yourself, open `ios/Contribrick.xcodeproj` in Xcode 27.2 and run it on an iOS 26 or newer simulator. No Apple account is needed. To run it on your own iPhone, follow the note in `ios/Config/Base.xcconfig`.

Test the game rules on macOS or Linux:

```bash
cd ios/GameCore && swift test -c release -Xswiftc -enable-testing
```

## Controls

| Action        | Keys / input                          |
| ------------- | ------------------------------------- |
| Move paddle   | Mouse, `←` `→` or `A` `D`, touch drag |
| Launch ball   | `Space` or click / tap                |
| Pause         | `P` or `Esc` (auto-pauses on blur)    |
| Mute          | `M`                                   |

## How it works

### Data

Contributions come from the public [github-contributions-api](https://github.com/grubersjoe/github-contributions-api) by grubersjoe (`/v4/{user}?y=all`), which reads public GitHub profiles. If that fails, the game can use GitHub's GraphQL API with an optional personal token, which is kept in memory only. Errors (user not found, empty graph, network, rate limit, auth) each get a clear message and offer the demo graph.

`buildModel()` in `js/20-data.js` turns the raw days into years, quarters, boss levels and stats such as total, active days and longest streak.

### Scoring

Each broken brick scores:

```
10 × contributions that day × combo multiplier
+ 25 × brick strength
+ 500 for the gold "best day" brick
```

The multiplier rises by 1 for every 6 consecutive breaks, up to ×5. It resets after a 2-second gap or when you lose a ball.

### Power-up drops

The drop chance grows with brick strength (6–17%). A pity timer guarantees a drop at least every 22 bricks, and gold bricks always drop one.

### Engine

The engine uses a fixed 1/240 s physics step with circle-vs-rect collision against neighbouring grid cells. The bounce angle depends on where the ball hits the paddle (up to 62°), and a minimum angle keeps the ball from flying horizontally. Ball speed ramps up as a run goes on.

## Project structure

```
contribrick/
├── js/                       # concatenated in filename order by build.py
│   ├── 00-core.js            # constants, math, RNG, settings, themes, power-up table
│   ├── 10-audio.js           # WebAudio sfx + chiptune sequencer
│   ├── 20-data.js            # contribution fetching, demo graph, level model, progress
│   ├── 30-fx.js              # sprite cache, capsules, identicons
│   ├── 40-game.js            # game engine + renderer
│   ├── 50-background.js      # ambient grid + animated logo
│   └── 60-ui.js              # screens, overlays, input, high scores
├── styles.css
├── index.template.html       # build.py fills in fonts, CSS and JS
├── build.py                  # -> Contribrick.html
├── build_font.py             # generates the Contrib pixel fonts (fontTools)
├── fonts/                    # generated WOFF fonts + base64 bundle
├── ios/                      # native iPhone app (Swift)
├── docs/                     # design, releases and tech debt
├── tests/smoke.js            # Node smoke test with a mocked DOM/canvas
└── tools/record-demo.cjs     # Playwright demo-video recorder
```

## Testing

```bash
python3 build.py && node tests/smoke.js
```

The smoke test needs Node and no npm packages. It runs the game in a mocked DOM and canvas with a seeded RNG and covers:

- fetch success, 404 and network errors, and the demo fallback
- power-ups and life loss
- level clear, moving on to the next level, game over and pause
- a full AI-played level

GitHub Actions runs the same check on every pull request and every push to `main`. Pull requests that touch `ios/` also test the game rules and build the iPhone app.

## Debug API

The bundle exposes `window.Contribrick`:

```js
Contribrick.startDemo('rubber-duck') // load a demo graph
Contribrick.ai(true)             // AI paddle on (false to turn off)
Contribrick.speed(4)             // simulation speed multiplier
Contribrick.spawnPowerup('fire') // drop a capsule: multi | fire | wide | life
Contribrick.givePowerup('wide')  // apply one immediately
Contribrick.forceClear()         // clear the level
Contribrick.loseBall()
Contribrick.state                // current game state
```

## Recording a demo video

`tools/record-demo.cjs` drives the game with Playwright and the AI paddle, fast-forwards calm stretches (marked with a "▶▶ N×" badge), and encodes a 1920×1080 H.264 MP4 with ffmpeg.

```bash
mkdir -p /tmp/gbrec && (cd /tmp/gbrec && npm install playwright)
NODE_PATH=/tmp/gbrec/node_modules node tools/record-demo.cjs <username> http://127.0.0.1:8791/Contribrick.html demo/out.mp4
```

Recorded videos in `demo/` are git-ignored.

## Deployment

Every push to `main` that changes the web game builds the bundle, runs the smoke test, and publishes it to GitHub Pages. The files that count are listed in `.github/workflows/pages.yml`. To publish by hand, run that workflow from the Actions tab.

## Rebuilding the fonts

The fonts only need rebuilding when the bitmaps in `build_font.py` change:

```bash
pip install fonttools
python3 build_font.py fonts ios/App/Fonts   # web fonts, then iPhone fonts
```

## Analytics

The live site counts visits and level starts, clears and game overs with [GoatCounter](https://www.goatcounter.com) (no cookies). GitHub usernames and tokens are never sent. It only runs on the live site, never on local copies. The numbers are at https://madhukoseke.goatcounter.com (sign-in needed). To switch it off, empty `GOATCOUNTER_CODE` in `js/00-core.js` and update `privacy.html`.

## Disclaimer

Contribrick is a fan project. It is not affiliated with or endorsed by GitHub. GitHub is a trademark of GitHub, Inc.

## License

[MIT](LICENSE)
