/* ==========================================================================
   Contribrick — core: constants, math, color, storage, settings, themes
   ========================================================================== */

const W = 720;               // logical game width
const H = 960;               // logical game height

/* ---------- analytics (GoatCounter) ----------
   GOATCOUNTER_CODE is the site code (CODE.goatcounter.com). Empty it to switch analytics off.
   The /count endpoint is called directly instead of loading count.js, which would
   send the page's query string, and with it the GitHub username. */
const GOATCOUNTER_CODE = 'madhukoseke';
const ANALYTICS_ON = !!GOATCOUNTER_CODE && typeof location !== 'undefined' && location.hostname === 'madhukoseke.github.io';
function track(path, isEvent = true) {
  if (!ANALYTICS_ON) return;
  const q = new URLSearchParams({ p: path, e: String(isEvent), rnd: Math.random().toString(36).slice(2, 7) });
  if (!isEvent && document.referrer) q.set('r', document.referrer);
  const img = new Image();
  img.referrerPolicy = 'origin';
  img.src = `https://${GOATCOUNTER_CODE}.goatcounter.com/count?${q}`;
}
const TAU = Math.PI * 2;
const DAY_MS = 86400000;

const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const rand = (a, b) => (b === undefined ? Math.random() * a : a + Math.random() * (b - a));
const randInt = (a, b) => Math.floor(a + Math.random() * (b - a + 1));
const choice = (arr) => arr[(Math.random() * arr.length) | 0];
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const fmt = (n) => Math.round(n).toLocaleString('en-US');
const plural = (n, one, many) => `${fmt(n)} ${n === 1 ? one : many || one + 's'}`;

const ease = {
  outQuad: (t) => 1 - (1 - t) * (1 - t),
  outCubic: (t) => 1 - Math.pow(1 - t, 3),
  inOutCubic: (t) => (t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2),
  outBack: (t) => {
    const c1 = 1.70158, c3 = c1 + 1;
    return 1 + c3 * Math.pow(t - 1, 3) + c1 * Math.pow(t - 1, 2);
  },
  outElastic: (t) => {
    if (t === 0 || t === 1) return t;
    return Math.pow(2, -10 * t) * Math.sin((t * 10 - 0.75) * (TAU / 3)) + 1;
  },
};

/* ---------- DOM helpers ---------- */
const $ = (sel, root = document) => root.querySelector(sel);
const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));
function h(tag, attrs, ...kids) {
  const node = document.createElement(tag);
  if (attrs) {
    for (const k in attrs) {
      const v = attrs[k];
      if (v == null || v === false) continue;
      if (k === 'class') node.className = v;
      else if (k === 'text') node.textContent = v;
      else if (k === 'html') node.innerHTML = v;
      else if (k === 'style' && typeof v === 'object') Object.assign(node.style, v);
      else if (k.startsWith('on') && typeof v === 'function') node.addEventListener(k.slice(2), v);
      else if (k === 'dataset') Object.assign(node.dataset, v);
      else node.setAttribute(k, v === true ? '' : v);
    }
  }
  for (const kid of kids.flat()) {
    if (kid == null || kid === false) continue;
    node.appendChild(typeof kid === 'string' || typeof kid === 'number' ? document.createTextNode(String(kid)) : kid);
  }
  return node;
}

/* ---------- hashing / seeded random ---------- */
function hashStr(str) {
  let x = 2166136261 >>> 0;
  for (let i = 0; i < str.length; i++) {
    x ^= str.charCodeAt(i);
    x = Math.imul(x, 16777619);
  }
  return x >>> 0;
}
function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/* ---------- dates (all contribution dates are treated as UTC calendar days) ---------- */
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const MONTHS_LONG = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const pad2 = (n) => (n < 10 ? '0' : '') + n;
function isoFromUTC(t) {
  const d = new Date(t);
  return `${d.getUTCFullYear()}-${pad2(d.getUTCMonth() + 1)}-${pad2(d.getUTCDate())}`;
}
function utcFromISO(s) {
  return Date.UTC(+s.slice(0, 4), +s.slice(5, 7) - 1, +s.slice(8, 10));
}
function localTodayISO() {
  const d = new Date();
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`;
}
function prettyDate(iso, withYear) {
  const m = +iso.slice(5, 7) - 1, d = +iso.slice(8, 10);
  return `${MONTHS_LONG[m]} ${d}${withYear ? ', ' + iso.slice(0, 4) : ''}`;
}

/* ---------- color ---------- */
function hexToRgb(hex) {
  let s = hex.replace('#', '');
  if (s.length === 3) s = s.split('').map((c) => c + c).join('');
  const n = parseInt(s, 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}
function rgbToHex(r, g, b) {
  return '#' + [r, g, b].map((v) => clamp(Math.round(v), 0, 255).toString(16).padStart(2, '0')).join('');
}
function rgba(hex, a) {
  const [r, g, b] = hexToRgb(hex);
  return `rgba(${r},${g},${b},${a})`;
}
function mixHex(a, b, t) {
  const A = hexToRgb(a), B = hexToRgb(b);
  return rgbToHex(lerp(A[0], B[0], t), lerp(A[1], B[1], t), lerp(A[2], B[2], t));
}
const lighten = (hex, t) => mixHex(hex, '#ffffff', t);
const darken = (hex, t) => mixHex(hex, '#000000', t);

const REDUCED_MOTION = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);
const IS_TOUCH = !!(window.matchMedia && window.matchMedia('(pointer: coarse)').matches);

/* ---------- storage (falls back to memory when localStorage is unavailable) ---------- */
const store = (() => {
  const mem = {};
  let ok = false;
  try {
    const k = '__gb_probe';
    window.localStorage.setItem(k, '1');
    window.localStorage.removeItem(k);
    ok = true;
  } catch (e) { ok = false; }
  // Saves from before the rename used a gitbreakout: prefix. Copy them over once; never overwrite newer data.
  if (ok) {
    try {
      const ls = window.localStorage, old = 'gitbreakout:', keys = [];
      for (let i = 0; i < ls.length; i++) keys.push(ls.key(i));
      for (const k of keys) {
        if (!k || !k.startsWith(old)) continue;
        const to = 'contribrick:' + k.slice(old.length);
        if (ls.getItem(to) === null) ls.setItem(to, ls.getItem(k));
      }
    } catch (e) { /* storage full or blocked: start fresh rather than fail to boot */ }
  }
  return {
    get(key, def) {
      try {
        const raw = ok ? window.localStorage.getItem(key) : mem[key];
        return raw == null ? def : JSON.parse(raw);
      } catch (e) { return def; }
    },
    set(key, val) {
      const raw = JSON.stringify(val);
      try { if (ok) window.localStorage.setItem(key, raw); else mem[key] = raw; }
      catch (e) { mem[key] = raw; }
    },
  };
})();

const settings = Object.assign(
  { sound: true, music: true, crt: true, shake: true, theme: 'classic' },
  store.get('contribrick:settings', {})
);
function saveSettings() { store.set('contribrick:settings', settings); }

/* ---------- themes: five-step ramps, quiet day to busiest day ---------- */
const THEMES = {
  classic: { name: 'Phosphor', cells: ['#131b21', '#12463a', '#11795a', '#22b57c', '#63f2a6'], accent: '#4deb9a', btn: '#14805a', btnEdge: '#0a4632' },
  halloween: { name: 'Halloween', cells: ['#1b1720', '#5a2410', '#b04a1c', '#f5822a', '#ffd76a'], accent: '#ff8a2b', btn: '#b5480f', btnEdge: '#5e2306' },
  winter: { name: 'Winter', cells: ['#141b26', '#16386b', '#2268c4', '#5cb4f7', '#c4ebff'], accent: '#66bcfa', btn: '#2468c9', btnEdge: '#0b3b8c' },
  neon: { name: 'Neon', cells: ['#1a1524', '#3b1a6b', '#7a2cc0', '#c642d8', '#ff7ae0'], accent: '#ff7ae0', btn: '#9b32c4', btnEdge: '#4d1566' },
  amber: { name: 'Amber CRT', cells: ['#1b1609', '#4a3000', '#8a5a00', '#d08a00', '#ffc34d'], accent: '#ffb000', btn: '#a96c00', btnEdge: '#4f3200' },
};
let theme = THEMES[settings.theme] || THEMES.classic;

/* ---------- power-ups (fixed arcade colors, independent of theme) ---------- */
const POWERUPS = {
  multi: { key: 'multi', name: 'Multiball', tag: 'git fork', desc: 'Every ball forks into three.', color: '#4de2ff', weight: 34 },
  fire: { key: 'fire', name: 'Fireball', tag: 'hotfix', desc: 'Burns straight through bricks for 7 seconds.', color: '#ff7a29', weight: 26 },
  wide: { key: 'wide', name: 'Wide paddle', tag: 'pair programming', desc: '60% more paddle for 15 seconds.', color: '#a78bfa', weight: 30 },
  life: { key: 'life', name: 'Extra life', tag: 'git revert', desc: 'One more ball in reserve.', color: '#ff5c8a', weight: 10 },
};
const GOLD = '#ffcf4a';
const ROSE = '#ff5c8a';
const FG = '#e6edf3';
const MUTED = '#8b949e';

const FONT = 'Contrib';
const FONT_DOTS = '"Contrib Dots"';
