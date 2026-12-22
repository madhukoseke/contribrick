/* Record a full-screen Contribrick demo video.
   Drives the real UI with Playwright, captures frames via the Chrome DevTools screencast,
   then encodes an H.264 MP4 with ffmpeg. The paddle is driven by the built-in AI and long
   stretches are fast-forwarded with Contribrick.speed() (a "▶▶ N×" badge marks them).

   Usage (Playwright installed anywhere on NODE_PATH):
     NODE_PATH=/tmp/gbrec/node_modules node tools/record-demo.cjs [username] [url] [out.mp4]
*/
'use strict';
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');
const { chromium } = require('playwright');

const USER = process.argv[2] || 'madhukoseke';
const URL = process.argv[3] || 'http://localhost:8791/Contribrick.html';
const OUT = path.resolve(process.argv[4] || path.join(__dirname, '..', 'demo', `contribrick-demo-${USER}.mp4`));
const VW = 1920, VH = 1080;
const FRAMES = path.join(require('os').tmpdir(), 'contribrick-frames');
const FPS = 30;

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const log = (...a) => console.log(new Date().toISOString().slice(11, 19), ...a);

(async () => {
  fs.rmSync(FRAMES, { recursive: true, force: true });
  fs.mkdirSync(FRAMES, { recursive: true });
  fs.mkdirSync(path.dirname(OUT), { recursive: true });

  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ viewport: { width: VW, height: VH }, deviceScaleFactor: 1 });
  const page = await context.newPage();
  page.on('console', (m) => { if (m.type() === 'error') log('page error:', m.text()); });
  page.on('pageerror', (e) => log('page exception:', e.message));

  /* ---------- screencast capture ---------- */
  const cdp = await context.newCDPSession(page);
  const frames = [];
  let capturing = false;
  cdp.on('Page.screencastFrame', (f) => {
    cdp.send('Page.screencastFrameAck', { sessionId: f.sessionId }).catch(() => {});
    if (!capturing) return;
    const file = path.join(FRAMES, `f${String(frames.length).padStart(6, '0')}.jpg`);
    fs.writeFileSync(file, Buffer.from(f.data, 'base64'));
    frames.push({ file, t: f.metadata.timestamp });
  });

  await page.goto(URL, { waitUntil: 'load' });
  await page.waitForFunction(() => document.body.dataset.screen === 'title', null, { timeout: 15000 });
  await page.evaluate(() => {
    const b = document.createElement('div');
    b.id = 'demo-ff';
    Object.assign(b.style, {
      position: 'fixed', top: '24px', right: '32px', zIndex: 100, padding: '8px 20px 10px',
      font: '32px Contrib, monospace', color: '#070b14', background: '#ffcf4a', borderRadius: '10px',
      boxShadow: '0 0 24px rgba(255,207,74,.6)', display: 'none',
    });
    document.body.appendChild(b);
  });
  const badge = (txt) => page.evaluate((t) => { const b = document.getElementById('demo-ff'); b.textContent = t || ''; b.style.display = t ? 'block' : 'none'; }, txt);
  const setSpeed = async (x) => { await page.evaluate((v) => window.Contribrick.speed(v), x); await badge(x > 1 ? `▶▶ ${x}×` : ''); };
  const state = () => page.evaluate(() => {
    const S = window.Contribrick.state;
    const o = document.querySelector('.overlay');
    return {
      screen: document.body.dataset.screen,
      overlay: o && !o.hidden ? (o.classList.contains('over') ? 'over' : o.classList.contains('clear') ? 'clear' : 'pause') : '',
      text: o && !o.hidden ? o.textContent : '',
      phase: S && S.phase, alive: S && S.alive, total: S && S.total, done: S && S.done,
      level: S && S.level.title, score: S && S.run.score, lives: S && S.run.lives,
    };
  });
  const clickButton = async (re) => {
    const btns = page.locator('button');
    const n = await btns.count();
    for (let i = 0; i < n; i++) {
      const b = btns.nth(i);
      if (re.test((await b.textContent()) || '') && await b.isVisible()) {
        const box = await b.boundingBox();
        await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2, { steps: 12 });
        await sleep(350);
        await b.click();
        return true;
      }
    }
    return false;
  };

  await cdp.send('Page.startScreencast', { format: 'jpeg', quality: 90, maxWidth: VW, maxHeight: VH, everyNthFrame: 1 });
  capturing = true;
  log('recording');

  /* ---------- 1. title screen + attract mode ---------- */
  await sleep(4500);
  const input = page.locator('#user');
  const ib = await input.boundingBox();
  await page.mouse.move(ib.x + ib.width * 0.6, ib.y + ib.height / 2, { steps: 20 });
  await input.click();
  await sleep(400);
  await page.keyboard.type(USER, { delay: 120 });
  await sleep(700);
  await page.keyboard.press('Enter');
  log('loading', USER);

  /* ---------- 2. level select / profile ---------- */
  await page.waitForFunction(() => document.body.dataset.screen === 'levels' || /Couldn|No GitHub user|having a moment|Too many/.test(document.getElementById('app').textContent), null, { timeout: 60000 });
  if ((await state()).screen !== 'levels') throw new Error('profile failed to load: ' + (await page.textContent('#app')).slice(0, 200));
  await sleep(1800);
  const gb = await page.locator('.year-graph').boundingBox();
  if (gb) {
    // sweep the graph so the GitHub-style tooltips show
    for (const [fx, fy] of [[0.12, 0.55], [0.3, 0.7], [0.5, 0.45], [0.7, 0.8], [0.86, 0.6], [0.95, 0.5]]) {
      await page.mouse.move(gb.x + gb.width * fx, gb.y + gb.height * fy, { steps: 25 });
      await sleep(650);
    }
  }
  const cards = page.locator('.qcard');
  for (let i = 0; i < Math.min(5, await cards.count()); i++) {
    const cb = await cards.nth(i).boundingBox();
    if (cb) { await page.mouse.move(cb.x + cb.width / 2, cb.y + cb.height / 2, { steps: 10 }); await sleep(450); }
  }
  await sleep(600);
  await clickButton(/^Play/);
  log('playing');

  /* ---------- 3. play through the year's campaign ---------- */
  for (let levelNo = 0; levelNo < 12; levelNo++) {
    await page.waitForFunction(() => window.Contribrick.state && window.Contribrick.state.phase, null, { timeout: 15000 });
    await page.evaluate(() => window.Contribrick.ai(true));
    const st0 = await state();
    log(`level ${levelNo + 1}: ${st0.level} (${st0.total} bricks)`);
    await setSpeed(1);
    await sleep(levelNo === 0 ? 6000 : 3500); // intro pop-in + banner + first hits in real time

    if (levelNo === 0) {
      // showcase every power-up at normal speed
      for (const [type, wait] of [['wide', 3000], ['multi', 3500], ['fire', 4000], ['life', 2500]]) {
        await page.evaluate((t) => window.Contribrick.spawnPowerup(t), type);
        await sleep(wait);
        const s = await state();
        if (s.done || s.phase === 'clearing') break;
      }
    }

    const ff = levelNo === 0 ? 6 : 10;
    let fast = false;
    const t0 = Date.now();
    for (;;) {
      const s = await state();
      if (s.overlay) break;
      if (s.phase === 'clearing' || s.phase === 'dead' || s.phase === 'over') {
        if (fast) { await setSpeed(1); fast = false; }
      } else if (s.phase === 'play' && s.alive > 2 && !fast) {
        await setSpeed(ff); fast = true;
      } else if (s.alive <= 2 && fast) {
        await setSpeed(1); fast = false; // finish each level in real time
      }
      if (Date.now() - t0 > 150000 && !s.done && s.phase === 'play') {
        log('  level is dragging; sweeping the last bricks');
        await page.evaluate(() => window.Contribrick.forceClear());
      }
      await sleep(200);
    }
    await setSpeed(1);
    const s = await state();
    log(`  -> ${s.overlay === 'over' ? 'game over' : 'cleared'}  score ${s.score}`);
    await sleep(4200); // let the tally / stars play out

    if (s.overlay === 'over') { await clickButton(/Try again/); continue; }
    if (/YOU BEAT/.test(s.text)) { await sleep(1500); await clickButton(/Level select/); break; }
    if (!(await clickButton(/^(Next|Boss):/))) { await clickButton(/Level select/); break; }
  }

  /* ---------- 4. finale on the profile ---------- */
  await page.waitForFunction(() => document.body.dataset.screen === 'levels', null, { timeout: 15000 }).catch(() => {});
  await sleep(1500);
  const cards2 = page.locator('.qcard');
  for (let i = 0; i < Math.min(5, await cards2.count()); i++) {
    const cb = await cards2.nth(i).boundingBox();
    if (cb) { await page.mouse.move(cb.x + cb.width / 2, cb.y + cb.height / 2, { steps: 10 }); await sleep(500); }
  }
  await page.mouse.move(VW / 2, 40, { steps: 15 });
  await sleep(3000);

  capturing = false;
  await cdp.send('Page.stopScreencast');
  await browser.close();
  log(`captured ${frames.length} frames`);

  /* ---------- encode ---------- */
  const list = ['ffconcat version 1.0'];
  for (let i = 0; i < frames.length; i++) {
    const d = i + 1 < frames.length ? Math.max(0.001, frames[i + 1].t - frames[i].t) : 1 / FPS;
    list.push(`file '${frames[i].file}'`, `duration ${d.toFixed(4)}`);
  }
  list.push(`file '${frames[frames.length - 1].file}'`);
  const listFile = path.join(FRAMES, 'list.ffconcat');
  fs.writeFileSync(listFile, list.join('\n'));
  const span = frames[frames.length - 1].t - frames[0].t;
  log(`encoding ${span.toFixed(1)}s (avg ${(frames.length / span).toFixed(1)} captured fps)`);
  execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-f', 'concat', '-safe', '0', '-i', listFile,
    '-vf', `fps=${FPS},scale=${VW}:${VH}:flags=lanczos,format=yuv420p`,
    '-c:v', 'libx264', '-preset', 'slow', '-crf', '18', '-movflags', '+faststart', OUT], { stdio: 'inherit' });
  log('wrote', OUT);
})().catch((e) => { console.error(e); process.exit(1); });
