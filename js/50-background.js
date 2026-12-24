/* ==========================================================================
   Background — ambient contribution grid, title logo, attract-mode ball
   ========================================================================== */

/* 5-row letters (I is one column wide, N is five), centered on a 53 x 7 grid. */
const LOGO_GLYPHS = {
  C: ['.###', '#...', '#...', '#...', '.###'],
  N: ['#...#', '##..#', '#.#.#', '#..##', '#...#'],
  I: ['#', '#', '#', '#', '#'],
  T: ['####', '.##.', '.##.', '.##.', '.##.'],
  B: ['###.', '#..#', '###.', '#..#', '###.'],
  R: ['###.', '#..#', '###.', '#.#.', '#..#'],
  K: ['#..#', '#.#.', '##..', '#.#.', '#..#'],
  O: ['.##.', '#..#', '#..#', '#..#', '.##.'],
};
const LOGO_COLS = 53, LOGO_ROWS = 7;

function logoBitmap(word) {
  const rows = Array.from({ length: LOGO_ROWS }, () => new Array(LOGO_COLS).fill(0));
  const width = Array.from(word).reduce((w, ch) => w + LOGO_GLYPHS[ch][0].length + 1, -1);
  let x = Math.floor((LOGO_COLS - width) / 2);
  for (const ch of word) {
    const gl = LOGO_GLYPHS[ch];
    for (let r = 0; r < 5; r++) for (let c = 0; c < gl[r].length; c++) if (gl[r][c] === '#') rows[r + 1][x + c] = 1;
    x += gl[0].length + 1;
  }
  return rows;
}

const Background = (() => {
  let canvas, g, dpr = 1;
  let vw = 0, vh = 0, pitch = 16, cell = 12, cols = 0, rows = 0, ox = 0, oy = 0;
  let cells = null;      // Float32Array of current level (0..4, fractional while fading)
  let target = null;     // resting level
  let hitT = null;       // knock-out timers
  let logo = null;       // { c0, r0, bits, glow:Float32Array }
  let slotEl = null;
  let mode = 'title';    // title | menu | play
  let raf = 0, last = 0, acc = 0, sparkT = 0;
  const ball = { x: 0, y: 0, vx: 0, vy: 0, on: false, trail: [] };
  const LOGO_BITS = logoBitmap('CONTRIBRICK');

  function init(cv) {
    canvas = cv;
    g = canvas.getContext('2d');
    window.addEventListener('resize', layout);
    window.addEventListener('scroll', followSlot, { passive: true });
    layout();
    last = performance.now();
    raf = requestAnimationFrame(frame);
  }

  function layout() {
    if (!canvas) return;
    dpr = Math.min(window.devicePixelRatio || 1, 2);
    vw = window.innerWidth; vh = window.innerHeight;
    canvas.width = Math.round(vw * dpr);
    canvas.height = Math.round(vh * dpr);
    canvas.style.width = vw + 'px';
    canvas.style.height = vh + 'px';
    // grid pitch: the logo (53 cells) must fit inside its slot
    let slotW = Math.min(vw - 32, 960);
    if (slotEl && mode === 'title') {
      const r = slotEl.getBoundingClientRect();
      if (r.width > 0) slotW = r.width;
    }
    pitch = clamp(Math.floor(slotW / LOGO_COLS), 6, 18);
    cell = Math.max(4, Math.round(pitch * 0.78));
    cols = Math.ceil(vw / pitch) + 1;
    rows = Math.ceil(vh / pitch) + 1;
    ox = Math.round((vw - cols * pitch) / 2);
    oy = 0;
    const n = cols * rows;
    cells = new Float32Array(n);
    target = new Float32Array(n);
    hitT = new Float32Array(n);
    const rng = mulberry32(1234);
    for (let i = 0; i < n; i++) {
      const v = rng();
      target[i] = v < 0.82 ? 0 : v < 0.94 ? 1 : v < 0.985 ? 2 : 3;
      cells[i] = target[i];
    }
    placeLogo();
    if (!ball.on) resetBall();
    draw();
  }

  function placeLogo() {
    logo = null;
    if (mode !== 'title' || !slotEl) return;
    const r = slotEl.getBoundingClientRect();
    if (r.width <= 0) return;
    const c0 = Math.round((r.left + r.width / 2 - ox) / pitch - LOGO_COLS / 2);
    const r0 = Math.round((r.top + r.height / 2 - oy) / pitch - LOGO_ROWS / 2);
    const glow = new Float32Array(LOGO_COLS * LOGO_ROWS);
    const rng = mulberry32(99);
    const lv = new Uint8Array(LOGO_COLS * LOGO_ROWS);
    for (let y = 0; y < LOGO_ROWS; y++) for (let x = 0; x < LOGO_COLS; x++) {
      lv[y * LOGO_COLS + x] = LOGO_BITS[y][x] ? (rng() < 0.18 ? 3 : 4) : rng() < 0.12 ? 1 : 0;
    }
    logo = { c0, r0, glow, lv };
  }

  // the canvas is fixed to the window, so move the logo along with its slot
  function followSlot() {
    if (!logo || !slotEl) return;
    const r = slotEl.getBoundingClientRect();
    const r0 = Math.round((r.top + r.height / 2 - oy) / pitch - LOGO_ROWS / 2);
    if (r0 !== logo.r0) { logo.r0 = r0; draw(); }
  }

  function resetBall() {
    ball.x = vw * 0.3; ball.y = vh * 0.75;
    const a = -Math.PI / 4 + rand(-0.3, 0.3);
    const sp = clamp(vw * 0.35, 220, 420);
    ball.vx = Math.cos(a) * sp; ball.vy = Math.sin(a) * sp;
    ball.trail = [];
    ball.on = true;
  }

  function setMode(m, slot) {
    mode = m;
    if (slot !== undefined) slotEl = slot;
    layout();
  }

  function logoCellAt(px, py) {
    if (!logo) return -1;
    const c = Math.floor((px - ox) / pitch) - logo.c0;
    const r = Math.floor((py - oy) / pitch) - logo.r0;
    if (c < 0 || r < 0 || c >= LOGO_COLS || r >= LOGO_ROWS) return -1;
    return LOGO_BITS[r][c] ? r * LOGO_COLS + c : -1;
  }

  function knock(px, py) {
    const c = Math.floor((px - ox) / pitch), r = Math.floor((py - oy) / pitch);
    if (c < 0 || r < 0 || c >= cols || r >= rows) return;
    const i = r * cols + c;
    if (hitT[i] <= 0) { hitT[i] = 4 + Math.random() * 3; cells[i] = 4; }
  }

  function stepBall(dt) {
    const R = Math.max(4, pitch * 0.4);
    const nx = ball.x + ball.vx * dt, ny = ball.y + ball.vy * dt;
    // letter cells: test the axis that crossed into the cell
    const hitX = logoCellAt(nx + Math.sign(ball.vx) * R, ball.y);
    const hitY = logoCellAt(ball.x, ny + Math.sign(ball.vy) * R);
    if (hitX >= 0) { ball.vx = -ball.vx; if (logo) logo.glow[hitX] = 1; }
    if (hitY >= 0) { ball.vy = -ball.vy; if (logo) logo.glow[hitY] = 1; }
    if (hitX < 0) ball.x = nx;
    if (hitY < 0) ball.y = ny;
    if (ball.x < R) { ball.x = R; ball.vx = Math.abs(ball.vx); }
    if (ball.x > vw - R) { ball.x = vw - R; ball.vx = -Math.abs(ball.vx); }
    if (ball.y < R) { ball.y = R; ball.vy = Math.abs(ball.vy); }
    if (ball.y > vh - R) { ball.y = vh - R; ball.vy = -Math.abs(ball.vy); }
    knock(ball.x, ball.y);
    ball.trail.push(ball.x, ball.y);
    if (ball.trail.length > 20) ball.trail.splice(0, 2);
  }

  function update(dt) {
    const n = cells.length;
    // knocked-out cells flash, then go dark, then regrow
    for (let i = 0; i < n; i++) {
      if (hitT[i] > 0) {
        hitT[i] -= dt;
        const t = hitT[i];
        cells[i] = t > 3.6 ? 4 : t > 0.8 ? Math.max(0, cells[i] - dt * 8) : target[i] * (1 - t / 0.8);
        if (t <= 0) { hitT[i] = 0; cells[i] = target[i]; }
      } else if (cells[i] !== target[i]) {
        cells[i] += (target[i] - cells[i]) * Math.min(1, dt * 1.5);
        if (Math.abs(cells[i] - target[i]) < 0.02) cells[i] = target[i];
      }
    }
    // random cells light up like new commits
    sparkT -= dt;
    if (sparkT <= 0) {
      sparkT = mode === 'play' ? 0.5 : 0.06;
      const i = (Math.random() * n) | 0;
      if (hitT[i] <= 0) cells[i] = 2 + Math.random() * 2.4;
    }
    if (logo) for (let i = 0; i < logo.glow.length; i++) if (logo.glow[i] > 0) logo.glow[i] = Math.max(0, logo.glow[i] - dt * 2.5);
    if (ball.on && mode === 'title' && !REDUCED_MOTION) {
      const sub = 4;
      for (let s = 0; s < sub; s++) stepBall(dt / sub);
    }
  }

  let sprKey = '', spr = null;
  function sprites() {
    const k = theme.name + cell + '@' + dpr;
    if (k === sprKey) return spr;
    sprKey = k;
    const rr = Math.max(1, cell * 0.2);
    const pad = Math.ceil(cell * 0.9);
    const mk = (col, glow) => {
      const c = makeCanvas((cell + pad * 2) * dpr, (cell + pad * 2) * dpr);
      const x = c.getContext('2d');
      x.scale(dpr, dpr);
      if (glow) { x.shadowColor = rgba(theme.accent, 0.6); x.shadowBlur = cell * 0.9 * dpr; }
      fillRoundRect(x, pad, pad, cell, cell, rr, col);
      return c;
    };
    spr = { pad, plain: theme.cells.map((c) => mk(c, false)), glow: theme.cells.map((c) => mk(c, true)), white: mk('#ffffff', true) };
    return spr;
  }

  function draw() {
    if (!g) return;
    const S = sprites();
    const P = S.pad, SZ = cell + P * 2;
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    const bg = g.createRadialGradient(vw / 2, vh * 0.3, 0, vw / 2, vh * 0.4, Math.max(vw, vh) * 0.8);
    bg.addColorStop(0, '#0c1322');
    bg.addColorStop(1, '#05080f');
    g.fillStyle = bg;
    g.fillRect(0, 0, vw, vh);
    const ramp = theme.cells;
    const dim = mode === 'title' ? 0.42 : mode === 'menu' ? 0.32 : 0.22;
    const logoOn = !!logo;
    for (let r = 0; r < rows; r++) {
      for (let c = 0; c < cols; c++) {
        const x = ox + c * pitch - P, y = oy + r * pitch - P;
        if (logoOn) {
          const lc = c - logo.c0, lr = r - logo.r0;
          if (lc >= 0 && lr >= 0 && lc < LOGO_COLS && lr < LOGO_ROWS) {
            const li = lr * LOGO_COLS + lc;
            const on = LOGO_BITS[lr][lc];
            g.globalAlpha = on ? 1 : dim;
            g.drawImage((on ? S.glow : S.plain)[logo.lv[li]], x, y, SZ, SZ);
            const gl = logo.glow[li];
            if (gl > 0) { g.globalAlpha = gl * 0.8; g.drawImage(S.white, x, y, SZ, SZ); }
            continue;
          }
        }
        const v = cells[r * cols + c];
        const lo = Math.floor(v), f = v - lo;
        const a = v > 0.05 ? dim + (1 - dim) * Math.min(1, v / 4) * 0.55 : dim;
        g.globalAlpha = a;
        g.drawImage(S.plain[lo], x, y, SZ, SZ);
        if (f > 0.02 && lo < 4) { g.globalAlpha = a * f; g.drawImage(S.plain[lo + 1], x, y, SZ, SZ); }
      }
    }
    g.globalAlpha = 1;
    if (ball.on && mode === 'title' && !REDUCED_MOTION) {
      const R = Math.max(4, pitch * 0.4);
      const tr = ball.trail;
      g.fillStyle = theme.accent;
      for (let i = 0; i < tr.length / 2; i++) {
        g.globalAlpha = (i / (tr.length / 2)) * 0.3;
        g.beginPath(); g.arc(tr[i * 2], tr[i * 2 + 1], R * 0.8, 0, TAU); g.fill();
      }
      g.globalAlpha = 1;
      g.shadowColor = theme.accent;
      g.shadowBlur = 16;
      g.fillStyle = '#ffffff';
      g.beginPath(); g.arc(ball.x, ball.y, R, 0, TAU); g.fill();
      g.shadowBlur = 0;
    }
  }

  function frame(now) {
    raf = requestAnimationFrame(frame);
    const dt = Math.min(0.1, (now - last) / 1000);
    last = now;
    // throttle hard while a level is running (the game canvas covers most of it)
    const interval = mode === 'play' ? 1 / 8 : REDUCED_MOTION ? 1 / 4 : mode === 'menu' ? 1 / 30 : 0;
    acc += dt;
    if (acc < interval) return;
    const step = Math.min(0.1, acc);
    acc = 0;
    if (!cells) return;
    update(step);
    draw();
  }

  return {
    init, setMode, layout,
    relayout() { layout(); },
    get mode() { return mode; },
  };
})();
