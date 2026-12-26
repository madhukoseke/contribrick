/* Node smoke test: runs the built Contribrick.html bundle against a tiny mocked DOM/canvas.
   Usage: node tests/smoke.js [Contribrick.html] */
'use strict';
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const htmlPath = process.argv[2] || path.join(__dirname, '..', 'Contribrick.html');
const html = fs.readFileSync(htmlPath, 'utf8');
const js = html.slice(html.indexOf('<script>\n') + 9, html.lastIndexOf('</script>'));

/* ---------------- fake clock + rAF ---------------- */
let now = 1000;
let rafQ = [];
let rafId = 0;
function tick(ms) {
  now += ms;
  const q = rafQ; rafQ = [];
  for (const { fn } of q) fn(now);
}

/* ---------------- minimal DOM ---------------- */
function ctx2d() {
  const store = { canvas: null };
  const grad = { addColorStop() {} };
  return new Proxy(store, {
    get(t, k) {
      if (k in t) return t[k];
      if (k === 'createLinearGradient' || k === 'createRadialGradient') return () => grad;
      if (k === 'measureText') return (s) => ({ width: String(s).length * 8 });
      return () => {};
    },
    set(t, k, v) { t[k] = v; return true; },
  });
}

function matches(el, sel) {
  const m = sel.match(/^([a-z0-9]+)?((?:[#.][\w-]+|\[[\w-]+\])*)$/i);
  if (!m) return false;
  if (m[1] && el.tagName !== m[1].toUpperCase()) return false;
  const parts = m[2].match(/[#.][\w-]+|\[[\w-]+\]/g) || [];
  for (const p of parts) {
    if (p[0] === '#') { if (el.attrs.id !== p.slice(1)) return false; }
    else if (p[0] === '.') { if (!el.classList.contains(p.slice(1))) return false; }
    else if (!(p.slice(1, -1) in el.attrs)) return false;
  }
  return true;
}

class TextNode { constructor(t) { this._t = t; this.parentNode = null; } get textContent() { return this._t; } }

class El {
  constructor(tag) {
    this.tagName = String(tag).toUpperCase();
    this.children = [];
    this.parentNode = null;
    this.attrs = {};
    this.listeners = {};
    this.dataset = {};
    this._text = '';
    this.hidden = false;
    this.width = 300; this.height = 150;
    this.value = '';
    this.style = new Proxy({}, {
      get(t, k) { if (k === 'setProperty') return (a, b) => { t[a] = b; }; return t[k] || ''; },
      set(t, k, v) { t[k] = v; return true; },
    });
    const cls = new Set();
    this.classList = {
      add: (...c) => c.forEach((x) => cls.add(x)),
      remove: (...c) => c.forEach((x) => cls.delete(x)),
      toggle: (c, on) => { if (on === undefined) on = !cls.has(c); if (on) cls.add(c); else cls.delete(c); return on; },
      contains: (c) => cls.has(c),
      _set: cls,
    };
    if (this.tagName === 'CANVAS') this._ctx = ctx2d();
  }
  get className() { return Array.from(this.classList._set).join(' '); }
  set className(v) { this.classList._set.clear(); String(v).split(/\s+/).filter(Boolean).forEach((c) => this.classList._set.add(c)); }
  get id() { return this.attrs.id || ''; }
  get textContent() { return this._text + this.children.map((c) => c.textContent).join(''); }
  set textContent(v) { this._text = String(v); this.children = []; }
  set innerHTML(v) { this._text = String(v); this.children = []; }
  set src(v) { this.attrs.src = v; }
  setAttribute(k, v) { this.attrs[k] = String(v); if (k === 'hidden') this.hidden = true; if (k === 'class') this.className = v; if (k === 'value') this.value = v; }
  getAttribute(k) { return k in this.attrs ? this.attrs[k] : null; }
  removeAttribute(k) { delete this.attrs[k]; }
  appendChild(c) {
    if (c.parentNode) c.parentNode.children = c.parentNode.children.filter((x) => x !== c);
    c.parentNode = this; this.children.push(c); return c;
  }
  append(...cs) { cs.forEach((c) => this.appendChild(typeof c === 'string' ? new TextNode(c) : c)); }
  replaceChildren(...cs) { this.children.forEach((c) => { c.parentNode = null; }); this.children = []; this._text = ''; this.append(...cs); }
  addEventListener(t, fn) { (this.listeners[t] = this.listeners[t] || []).push(fn); }
  removeEventListener(t, fn) { this.listeners[t] = (this.listeners[t] || []).filter((f) => f !== fn); }
  dispatch(type, ev) {
    ev = Object.assign({ type, target: this, preventDefault() {}, stopPropagation() {} }, ev || {});
    for (const fn of (this.listeners[type] || []).slice()) fn(ev);
    return ev;
  }
  click() { if (this.attrs.disabled !== undefined) return; this.dispatch('click'); }
  focus() {}
  setPointerCapture() {}
  getContext() { return this._ctx; }
  toDataURL() { return 'data:image/png;base64,'; }
  getBoundingClientRect() { return { left: 0, top: 0, width: 720, height: 960, right: 720, bottom: 960 }; }
  get clientWidth() { return 800; }
  *walk() { for (const c of this.children) if (c instanceof El) { yield c; yield* c.walk(); } }
  querySelector(sel) { for (const e of this.walk()) if (matches(e, sel)) return e; return null; }
  querySelectorAll(sel) { return Array.from(this.walk()).filter((e) => matches(e, sel)); }
}

const body = new El('body');
const ids = {};
for (const id of ['bg', 'app', 'crt', 'toast']) {
  const e = new El(id === 'bg' ? 'canvas' : 'div');
  e.setAttribute('id', id);
  body.appendChild(e);
  ids[id] = e;
}
const document = {
  readyState: 'complete',
  body, documentElement: new El('html'), hidden: false,
  createElement: (t) => new El(t),
  createTextNode: (t) => new TextNode(t),
  querySelector: (s) => body.querySelector(s),
  querySelectorAll: (s) => body.querySelectorAll(s),
  addEventListener() {},
};

let fetchImpl = async () => { throw new TypeError('offline'); };
const winListeners = {};
const mem = {};
const window = {
  innerWidth: 1440, innerHeight: 960, devicePixelRatio: 1,
  matchMedia: () => ({ matches: false }),
  addEventListener(t, fn) { (winListeners[t] = winListeners[t] || []).push(fn); },
  removeEventListener(t, fn) { winListeners[t] = (winListeners[t] || []).filter((f) => f !== fn); },
  localStorage: { getItem: (k) => (k in mem ? mem[k] : null), setItem: (k, v) => { mem[k] = String(v); }, removeItem: (k) => { delete mem[k]; }, key: (i) => Object.keys(mem)[i] ?? null, get length() { return Object.keys(mem).length; } },
};
function fireWin(type, ev) { for (const fn of (winListeners[type] || []).slice()) fn(Object.assign({ type, target: body, preventDefault() {} }, ev)); }

const hits = [];   // analytics requests
const sandbox = {
  window, document, console,
  setTimeout, clearTimeout, setInterval, clearInterval, URLSearchParams, AbortController,
  location: { search: '', hostname: 'madhukoseke.github.io' },
  Image: class { set src(u) { hits.push(String(u)); } },
  performance: { now: () => now },
  requestAnimationFrame: (fn) => { rafQ.push({ fn, id: ++rafId }); return rafId; },
  cancelAnimationFrame: (id) => { rafQ = rafQ.filter((r) => r.id !== id); },
  fetch: (...a) => fetchImpl(...a),
};
vm.createContext(sandbox);

/* ---------------- helpers ---------------- */
let failures = 0;
function check(cond, msg) {
  console.log((cond ? '  ok   ' : '  FAIL ') + msg);
  if (!cond) failures++;
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const app = ids.app;
const text = () => app.textContent;
const findButton = (re) => app.querySelectorAll('button').find((b) => re.test(b.textContent));
function run(seconds, stopWhen) {
  for (let t = 0; t < seconds * 10; t++) { tick(100); if (stopWhen && stopWhen()) return true; }
  return false;
}
const overlayOpen = () => { const o = app.querySelector('.overlay'); return !!o && !o.hidden; };

(async () => {
  console.log('boot');
  // deterministic randomness so the run is reproducible
  vm.runInContext('(() => { let a = 12345; Math.random = () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; })()', sandbox);
  // saves from before the rename: one to carry over, one that must not replace newer data
  mem['gitbreakout:progress:old-player'] = JSON.stringify({ cleared: { '2024-Q1': { stars: 3, score: 9000 } }, hi: 9000 });
  mem['gitbreakout:settings'] = JSON.stringify({ theme: 'amber' });
  mem['contribrick:settings'] = JSON.stringify({ theme: 'winter' });
  vm.runInContext(js, sandbox, { filename: 'Contribrick.bundle.js' });
  await sleep(20);
  const GB = window.Contribrick;
  check(!!GB, 'debug hooks on window.Contribrick');
  check(JSON.parse(mem['contribrick:progress:old-player'] || '{}').hi === 9000, 'old progress is carried over');
  check(!!mem['gitbreakout:progress:old-player'], 'old saves are left in place');
  check(JSON.parse(mem['contribrick:settings']).theme === 'winter', 'newer settings are not overwritten');
  check(/Build more\. Play more\./.test(text()), 'title screen shows tagline');
  check(app.querySelectorAll('a').some((x) => /apps\.apple\.com\/app\/contribrick\/id6850547613/.test(x.getAttribute('href') || '')), 'title screen links to the iPhone app');
  check(/github\.com\//.test(text()), 'title screen has username field');
  run(1);

  console.log('data model (v4 API shape) via the title form');
  const days = [];
  for (let t = Date.UTC(2024, 0, 1); t <= Date.UTC(2025, 11, 31); t += 86400000) {
    const n = t / 86400000;
    const c = n % 3 === 0 ? 0 : (n % 11) + 1;
    days.push({ date: new Date(t).toISOString().slice(0, 10), count: c, level: c === 0 ? 0 : Math.min(4, 1 + (c >> 2)) });
  }
  let fetched = '';
  fetchImpl = async (url) => { fetched = url; return { ok: true, status: 200, json: async () => ({ total: {}, contributions: days }) }; };
  app.querySelector('#user').value = 'www.github.com/mock-user/repo?tab=x';   // pasted links work too
  app.querySelector('form').dispatch('submit');
  await sleep(1100);
  run(0.5);
  check(/jogruber\.de\/v4\/mock-user\?y=all/.test(fetched), 'public API called with ?y=all');
  check(/contributions in the last year/.test(text()), 'level select renders after a successful fetch');
  const model = GB.app.model;
  check(model && model.levels.length >= 8, `model has levels (${model && model.levels.length})`);
  check(model && model.years.every((Y) => Y.quarters.every((q) => q.state !== 'ok' || (q.cols >= 13 && q.cols <= 14))), 'quarters are 13-14 columns wide');
  check(app.querySelectorAll('.qcard').length >= 4, 'quarter cards rendered');
  const locked = app.querySelectorAll('.qcard').filter((c) => c.classList.contains('locked')).length;
  check(locked >= 3, `later quarters and boss start locked (${locked})`);
  const cards = app.querySelectorAll('.qcard');
  cards.find((c) => c.classList.contains('locked')).click();
  check(app.querySelector('.qcard') && !app.querySelector('.game-canvas'), 'clicking a locked card does not start it');
  check(!cards.some((c) => /Play/.test(c.textContent)), 'level cards do not offer a second Play');
  cards.find((c) => c.classList.contains('open')).click();
  check(!app.querySelector('.game-canvas'), 'clicking an open card only selects it');
  findButton(/^Play ▶/).click();
  check(!!app.querySelector('.game-canvas'), 'the Play button starts the selected level');
  fireWin('keydown', { key: 'p' });
  check(app.querySelector('.panel').getAttribute('aria-label') === 'Paused', 'the pause panel has a name for screen readers');
  findButton(/Level select/).click();

  console.log('error states');
  fetchImpl = async () => ({ ok: false, status: 404, json: async () => ({ error: 'User not found' }) });
  findButton(/Change user/).click();
  app.querySelector('#user').value = 'nobody-here';
  app.querySelector('form').dispatch('submit');
  await sleep(1100);
  check(/No GitHub user called @nobody-here/.test(text()), 'not-found message shown');
  fetchImpl = async () => { throw new TypeError('Failed to fetch'); };
  findButton(/Back/).click();
  app.querySelector('#user').value = 'someone';
  app.querySelector('form').dispatch('submit');
  await sleep(1100);
  check(/Couldn’t reach the contributions service/.test(text()), 'network error message shown');
  check(!!findButton(/Play demo graph/) && !!findButton(/Retry/), 'error offers Retry and Play demo graph');
  findButton(/Play demo graph/).click();
  await sleep(900);
  run(0.3);
  check(GB.app.model && GB.app.model.source === 'demo', 'demo graph loads from the error screen');

  console.log('gameplay: demo level with AI paddle');
  const L = await GB.startDemo('rubber-duck');
  check(/Power-ups/.test(text()), 'game screen with side panels');
  GB.ai(true);
  run(2);
  let S = GB.state;
  check(S && S.phase === 'play', `intro finished, phase=${S && S.phase}`);
  check(S.balls.length >= 1 && !S.balls[0].stuck, 'AI launched the ball');
  run(40, () => GB.state.done);
  S = GB.state;
  check(S.broken >= 8, `AI broke bricks (${S.broken}/${S.total}, lives ${S.run.lives}, score ${S.run.score})`);
  check(S.run.score > 0, 'score increases');
  check(S.balls.every((b) => Number.isFinite(b.x) && Number.isFinite(b.y) && b.x >= 0 && b.x <= 720 && b.y > 60), 'balls stay inside the field');

  console.log('power-ups');
  if (!GB.state.done) {
    run(0.5, () => GB.state.phase === 'play' && GB.state.balls.some((b) => !b.stuck));
    const before = GB.state.balls.length;
    GB.givePowerup('multi');
    check(GB.state.balls.length === Math.min(12, before * 3), `multiball splits (${before} -> ${GB.state.balls.length})`);
    GB.givePowerup('fire');
    check(GB.state.fireT > 6.9, 'fireball timer set');
    GB.givePowerup('wide');
    run(1);
    check(GB.state.done || GB.state.paddle.w > 150, `wide paddle grows (${GB.state.paddle.w.toFixed(0)})`);
    const lives = GB.state.run.lives;
    GB.givePowerup('life');
    check(GB.state.run.lives === Math.min(7, lives + 1), 'extra life');
    GB.spawnPowerup('multi');
    check(GB.state.caps.length >= 1, 'capsule spawns');
    const f0 = GB.state.fireT;
    run(2);
    check(GB.state.done || GB.state.fireT < f0 - 1.5 || GB.state.fireT > 6.9, `fireball timer counts down (${f0.toFixed(1)} -> ${GB.state.fireT.toFixed(1)})`);
  }

  console.log('life loss');
  if (!GB.state.done) {
    GB.ai(false);
    run(0.3, () => GB.state.phase === 'play');
    const lives = GB.state.run.lives;
    GB.loseBall();
    run(0.2);
    check(GB.state.run.lives === lives - 1 && GB.state.phase === 'dead', 'losing all balls costs a life');
    run(1.5);
    check(GB.state.phase === 'play' && GB.state.balls[0].stuck, 'new ball waits on the paddle');
    check(GB.state.wideT === 0 && GB.state.fireT === 0, 'timed power-ups reset on life loss');
  }

  console.log('level clear');
  GB.ai(true);
  GB.forceClear();
  run(4, overlayOpen);
  await sleep(50);
  check(/LEVEL CLEAR|YOU BEAT/.test(text()), 'clear overlay shown');
  check(GB.app.progress.cleared[L.id] && GB.app.progress.cleared[L.id].stars >= 1, 'progress saved with stars');
  await sleep(1500);
  check(/SCORE/.test(text()), 'score tally rendered');
  const nextBtn = findButton(/^(Next|Boss):/);
  check(!!nextBtn, 'next level offered after clear');
  const runIdBefore = GB.app.run.id;
  nextBtn.click();
  run(2);
  check(GB.app.run.id === runIdBefore && GB.app.run.runIndex === 1, 'run continues into the next level');
  check(GB.state.baseSpeed === Math.min(600, 448 + (GB.state.level.kind === 'boss' ? 40 : 0)), `speed scales with run (${GB.state.baseSpeed})`);

  console.log('game over');
  GB.ai(false);
  for (let i = 0; i < 12 && GB.state && !GB.state.done; i++) {
    if (GB.state.phase === 'play') GB.loseBall();
    run(1.5);
  }
  run(2);
  await sleep(20);
  check(/GAME OVER/.test(text()), 'game over overlay shown');
  check(!!findButton(/Try again/), 'game over offers Try again');
  const scores = JSON.parse(window.localStorage.getItem('contribrick:scores') || '[]');
  check(scores.length >= 1 && scores[0].score > 0, `high score recorded (${scores[0] && scores[0].score})`);

  console.log('pause');
  findButton(/Try again/).click();
  run(1.5);
  fireWin('keydown', { key: 'p' });
  check(text().includes('PAUSED'), 'P pauses with overlay');
  const t0 = GB.state.t;
  run(1);
  check(GB.state.t === t0, 'simulation frozen while paused');
  fireWin('keydown', { key: 'p' });
  run(0.5);
  check(GB.state.t > t0, 'P resumes');

  console.log('keyboard');
  const paddleX = () => GB.state.paddle.x;
  let x0 = paddleX();
  fireWin('keydown', { key: 'a', metaKey: true });
  run(0.3);
  check(paddleX() === x0, 'browser shortcuts do not move the paddle');
  fireWin('keydown', { key: 'ArrowLeft' });
  run(0.1);
  check(paddleX() < x0, 'arrow keys move the paddle');
  fireWin('blur');                       // the key is released in another window
  check(text().includes('PAUSED'), 'losing focus pauses');
  fireWin('keydown', { key: 'p' });
  x0 = paddleX();
  run(0.3);
  check(paddleX() === x0, 'the paddle is not stuck moving after losing focus');

  console.log('full AI run on a fresh level');
  await GB.startDemo('gaearon');
  GB.ai(true);
  run(300, () => GB.state.done);
  S = GB.state;
  console.log(`  info  ${S.t.toFixed(0)}s simulated: phase=${S.phase} broken=${S.broken}/${S.total} livesLost=${S.livesLost} score=${S.run.score} maxCombo=${S.maxCombo}`);
  check(S.broken / S.total > 0.5, 'AI makes real progress through a level');

  console.log('analytics');
  const paths = hits.map((u) => new URL(u).searchParams.get('p'));
  check(hits.length > 0 && hits.every((u) => u.startsWith('https://madhukoseke.goatcounter.com/count?')), `hits go to GoatCounter only (${hits.length})`);
  check(['/contribrick/', 'level-start', 'level-clear', 'game-over'].every((p) => paths.includes(p)), 'visit, level start, clear and game over are counted');
  check(!/mock-user|nobody-here|someone|gaearon|rubber-duck/.test(hits.join(' ')), 'usernames are never sent');

  console.log(failures ? `\n${failures} FAILED` : '\nall smoke checks passed');
  process.exit(failures ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
