# Contribrick — handoff / resume notes

Retro arcade brick breaker built from a GitHub contribution graph.
Formerly GitBreakout; renamed on 2026-12-21 because of the Git and Breakout trademarks.
Tagline: "Build more. Play more."
Deliverable: a single self-contained `Contribrick.html` (inline CSS/JS/fonts, no build deps at runtime).

## Requirements (from the brief)
- GitHub integration: enter any username, fetch the contribution graph
- Gameplay: paddle, ball, destroy contribution bricks
- Brick strength: higher contribution count = stronger brick
- Power-ups: multiball, fireball, wider paddle, extra life
- Levels: more contributions unlock more gameplay
- MUST be visually beautiful

## Status
DONE
- `build_font.py` — fontTools script that generates two WOFF pixel fonts from 5x7 bitmaps
  (+1 descender row; 1em = 8 px-units, crisp at multiples of 8px):
  - `Contrib` (solid, traced outlines) for UI/HUD/body
  - `Contrib Dots` (each pixel = rounded square like a contribution cell) for display text
  - Output: `fonts/contrib.woff`, `fonts/contrib-dots.woff`, `fonts/fonts.json` (base64 for embedding)
  - Private-use glyphs: U+E000 lock, U+E001 ball, U+E002 flame, U+E003 paddle, U+E004 cursor bar.
    Also ★ ♥ ✓ ▶ ◀ ▲ ▼ ■ arrows, en and em dashes, ×, …
  - Run: `python3 build_font.py fonts`
- `js/00-core.js` — constants (W=720, H=960 logical portrait), math/easing, DOM helper `h()`,
  seeded RNG (`hashStr`, `mulberry32`), UTC date helpers, color helpers, safe `store` (localStorage
  with memory fallback), `settings` {sound,music,crt,shake,theme}, `THEMES` (classic, halloween,
  winter, neon, amber; each has cells[0..4], accent, btn, btnEdge), `POWERUPS` (multi, fire, wide, life
  with color/weight/tag/desc), GOLD/ROSE/FG/MUTED, FONT/FONT_DOTS names, REDUCED_MOTION, IS_TOUCH.
- `js/10-audio.js` — `Sound` (WebAudio): init() on first user gesture, sfx (paddle, wall, brickHit(row,combo),
  brickBreak, burn, gold, tick, launch, drop, powerup(key), lose, clear, over, star, count, ui, confirm),
  chiptune sequencer startMusic('title'|'game'), setMusicMode, stopMusic, duck, setSound, setMusic.
  Brick notes = C-major pentatonic by row, rising with combo.
- `js/20-data.js` —
  - `fetchPublicGraph(login)`: https://github-contributions-api.jogruber.de/v4/{user}?y=all
    (fallback ?y=last). Response: `{ total: {...}, contributions: [{date,count,level 0-4}] }`
  - `fetchGraphQLGraph(login, token)`: official GitHub GraphQL fallback (optional token, memory only)
  - `demoGraph(login)`: deterministic 3-year offline graph seeded by username
  - `GraphError(kind)` kinds: notfound | empty | network | service | ratelimit | auth
  - `buildModel(raw)` → { login, name, source, avatar, years[newest first], levels[campaign order],
    stats{total,lastYear,activeDays,longest,best,firstYear}, progressKey }
    - year: { year, days, total, graph{totalCols,cells,months,qStart,spans}, quarters[4], boss, playable }
    - level: { id '2026-Q1' | '2026-best', kind quarter|boss, year, q, title, short, range, sentence,
      cells[{col,row,day}], cols (13-14), months[{col,label}], bricks, total, best, state ok|empty|future }
    - Boss "Best of YEAR" = that year's 13 strongest weeks, kept in chronological order
  - Progress: loadProgress/saveProgress, isUnlocked (first playable quarter of each year open;
    the rest unlock in order; boss after all quarters cleared), lockReason, nextLevelAfter, suggestedLevel

NOTE: the live contributions API was verified from a browser on 2026-12-08 (torvalds: 16 years,
80 levels); the response is `{ total, contributions: [{date, count, level}] }` as expected.

DONE (2026-12-08 session)
- `js/30-fx.js` — roundRectPath (arcTo), `Sprites.get(theme, scale)` brick cache (lv 1-4 with baked glow,
  gold with star, white flash, ghost cell, ball/fire glow sprites), `drawCapsule`/`drawCapsuleIcon`
  (dots / flame / arrows / heart), `capsuleDataURL` for DOM legends, `identicon(login)`.
- `js/40-game.js` — `Game` engine + renderer per the spec (layout constants, fixed 1/240 s step,
  circle-vs-rect on grid neighbours, min 18° angle, paddle angle up to 62°, fireball pierce, speed curve,
  drop chances + pity drop, all four power-ups, combo/mult scoring, intro pop-in, particles, rings,
  shake, slow-mo last brick, HUD, stars + bonuses). AI paddle aims at a random live brick.
- `js/50-background.js` — `Background` ambient grid (sprite-cached cells), 53x7 CONTRIBRICK logo
  snapped to the grid over `.logo-slot`, attract ball that bounces off letters and knocks out cells.
  Modes title / menu (30fps) / play (8fps). Reduced motion = no ball, 4fps.
- `js/60-ui.js` — `UI` screens: title, loading (+ error states), level select (profile, year graph
  with tooltips + quarter highlight, quarter cards on graph spans, boss card, detail + Play), game
  (cabinet + side panels when wide), overlays (pause, clear tally, year complete, game over).
  Input: mouse absolute, ←/→ A/D, Space/click launch, P/Esc pause, M mute, touch relative drag,
  auto-pause on blur. `?user=NAME` (and `&demo`) deep link. Local high scores (top 8).
  Debug: `window.Contribrick` { startDemo, forceClear, spawnPowerup, givePowerup, loseBall, ai, state, app }.
- `styles.css`, `index.template.html`, `build.py` → `Contribrick.html` (~150 KB, self-contained).
- `tests/smoke.js` — Node smoke test with a mocked DOM/canvas and seeded Math.random (fetch success,
  404 + network errors, demo fallback, AI play, power-ups, life loss, clear → next level, game over,
  pause, full AI clear). `.claude/launch.json` serves the folder on :8791 for browser checks.

DONE (2026-12-13 session)
- README rewritten to match the code (per-year quarter + boss levels, real scoring formula,
  controls, deep links, debug API incl. `speed()`); MIT `LICENSE` added. (PR #1)
- `.github/workflows/ci.yml` — on push to main + every PR: `python3 build.py` then
  `node tests/smoke.js`; uploads `Contribrick.html` as a run artifact.
- `.github/workflows/pages.yml` — on push to main (or manual "Run workflow"): build + smoke test,
  then publish `_site/` to GitHub Pages (`index.html` and `Contribrick.html` are both the bundle,
  plus `.nojekyll`). A failing smoke test blocks the deploy. (PR #2)
- Pages enabled with build type "GitHub Actions"; repo homepage set to the live URL.
- Verified live on 2026-12-13: `?user=octocat` fetched the real public graph over HTTPS,
  a level started and played with the AI paddle.

## Deploy
Live: https://madhukoseke.github.io/contribrick/  (deep link: `?user=NAME`, add `&demo` for offline graph)
- Deploys automatically: merge to `main` → "Deploy to GitHub Pages" workflow → live in ~1 min.
- `Contribrick.html` stays git-ignored; CI builds it, so never commit the bundle.
- Manual redeploy: `gh workflow run pages.yml`; check runs with `gh run list --workflow pages.yml`.
- Pages settings: repo Settings → Pages → Source "GitHub Actions" (no gh-pages branch).

## How to run
    python3 build.py                 # bundle → Contribrick.html
    node tests/smoke.js              # smoke test (expects "all smoke checks passed")
    python3 -m http.server 8791      # then open http://127.0.0.1:8791/Contribrick.html

## Possible follow-ups
- Real-device touch playtest (only emulated mobile viewport was checked).
- Balance pass on speed/drop rates with human play; sparse quarters can drag at the end.
- Sound was not audibly verified (headless browser).

## Design notes
- Palette: CRT glass #070b14 with radial depth; GitHub cells #161b22 / #0e4429 / #006d32 / #26a641 / #39d353;
  capsules cyan #4de2ff, ember #ff7a29, violet #a78bfa, rose #ff5c8a; gold #ffcf4a; text #e6edf3 / #8b949e.
- Type scale in multiples of 8px (16 / 24 / 32 / 48 / 64 / 96).
- Copy: sentence case in menus. Arcade caps only for arcade moments (SCORE, GAME OVER).
  Light git puns on power-ups: git fork, hotfix, pair programming, git revert.
- Buttons: GitHub-green primary with a pressable arcade bottom shadow; visible focus rings.
