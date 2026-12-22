/* ==========================================================================
   Game — brick-breaker engine + renderer (fixed timestep, logical 720x960)
   ========================================================================== */

const HUD_H = 64;
const WALL_TOP = 128;
const PITCH = 46;
const CELL = 38;
const PADDLE_Y = 892;
const PADDLE_H = 18;
const PADDLE_W = 104;
const PADDLE_WIDE = 166;
const BALL_R = 9;
const FIELD_L = 12, FIELD_R = W - 12, FIELD_T = HUD_H + 10;
const STEP = 1 / 240;
const MIN_VERT = Math.sin((18 * Math.PI) / 180);
const MAX_BOUNCE = (62 * Math.PI) / 180;
const DROP_CHANCE = [0, 0.06, 0.09, 0.13, 0.17];
const PITY_DROP = 22;
const MAX_FALLING = 3;
const MAX_BALLS = 12;
const MAX_LIVES = 7;
const FIRE_TIME = 7;
const WIDE_TIME = 15;
const COMBO_WINDOW = 2;
const INTRO_TIME = 1.2;

const Game = (() => {
  let canvas = null, g = null, scale = 1;
  let S = null;
  let cb = {};
  let raf = 0, lastFrame = 0, acc = 0;
  let paused = false;
  let timeScale = 1;   // debug fast-forward (demo recordings)
  let backdrop = null, backdropKey = '';
  const input = { pointerX: null, left: false, right: false, ai: false };

  /* ---------------- setup ---------------- */
  function init(cv) {
    canvas = cv;
    g = canvas.getContext('2d');
  }

  function resize(cssW, cssH, dpr) {
    if (!canvas) return;
    const ratio = Math.min(dpr || 1, 2.5);
    canvas.width = Math.max(1, Math.round(cssW * ratio));
    canvas.height = Math.max(1, Math.round(cssH * ratio));
    canvas.style.width = cssW + 'px';
    canvas.style.height = cssH + 'px';
    scale = canvas.width / W;
    backdropKey = '';
    if (S) render();
  }

  function speedBase(run, level) {
    return Math.min(600, 430 + 18 * (run.runIndex || 0) + (level.kind === 'boss' ? 40 : 0));
  }

  function start(model, level, run, callbacks) {
    cb = callbacks || {};
    const cols = level.cols;
    const x0 = Math.round((W - (cols * PITCH - 8)) / 2);
    const bricks = [], ghosts = [], grid = new Array(cols * 7).fill(null);
    const bestDay = level.best;
    let goldDone = false;
    for (const c of level.cells) {
      const x = x0 + c.col * PITCH, y = WALL_TOP + c.row * PITCH;
      if (c.day.count > 0) {
        const gold = !goldDone && bestDay && c.day === bestDay;
        if (gold) goldDone = true;
        const lvl = clamp(c.day.level || 1, 1, 4);
        const hp = gold ? (level.kind === 'boss' ? 6 : 5) : lvl;
        const br = { col: c.col, row: c.row, x, y, day: c.day, hp, maxHp: hp, lvl, gold, alive: true, flash: 0, pop: 0, appear: 0 };
        bricks.push(br);
        grid[c.col * 7 + c.row] = br;
      } else {
        ghosts.push({ x, y, day: c.day });
      }
    }
    // chronological pop-in order
    const order = bricks.slice().sort((a, b) => a.day.t - b.day.t);
    order.forEach((br, i) => { br.appear = (i / Math.max(1, order.length)) * (INTRO_TIME - 0.25); });

    S = {
      model, level, run, cols, x0, bricks, ghosts, grid, order,
      alive: bricks.length, total: bricks.length,
      t: 0, phase: 'intro', phaseT: 0,
      paddle: { x: W / 2, w: PADDLE_W, vx: 0, squash: 0 },
      balls: [], caps: [], parts: [], rings: [], texts: [],
      fireT: 0, wideT: 0,
      combo: 0, comboT: 0, maxCombo: 0, mult: 1,
      sinceLife: 0, sinceDrop: 0, livesLost: 0, levelScore: 0, broken: 0,
      shake: 0, flash: 0, flashColor: null, slowT: 0, bannerA: 1, hudPulse: 0,
      baseSpeed: speedBase(run, level),
      aiLaunchT: 0, started: performance.now(),
      motes: REDUCED_MOTION ? [] : Array.from({ length: 30 }, () => ({
        x: frand(FIELD_L, FIELD_R), y: frand(FIELD_T, H), vy: -frand(4, 14), vx: frand(-4, 4), s: frand(1, 2.4), a: frand(0.08, 0.3), ph: frand(TAU),
      })),
      scoreShown: 0, padGlow: 0, padHitX: 0,
      done: false,
    };
    newBall();
    backdropKey = '';
    paused = false;
    acc = 0;
    lastFrame = performance.now();
    cancelAnimationFrame(raf);
    raf = requestAnimationFrame(frame);
  }

  function stop() {
    cancelAnimationFrame(raf);
    raf = 0;
    S = null;
    paused = false;
  }

  function newBall() {
    S.balls.length = 0;
    S.balls.push({ x: S.paddle.x, y: PADDLE_Y - BALL_R - 1, vx: 0, vy: 0, stuck: true, off: rand(-14, 14), trail: [], trailT: 0 });
  }

  /* ---------------- input ---------------- */
  function setPointer(x) { input.pointerX = x; }
  function nudge(dx) {
    if (!S) return;
    input.pointerX = clamp((input.pointerX == null ? S.paddle.x : input.pointerX) + dx, FIELD_L, FIELD_R);
  }
  function setKey(dir, down) {
    if (dir < 0) input.left = down; else input.right = down;
    if (down) input.pointerX = null;
  }

  function launch() {
    if (!S || paused) return false;
    if (S.phase === 'intro') { skipIntro(); return true; }
    if (S.phase !== 'play') return false;
    let did = false;
    for (const b of S.balls) {
      if (!b.stuck) continue;
      const a = clamp(b.off / (S.paddle.w / 2), -1, 1) * 0.45 + rand(-0.08, 0.08);
      const sp = currentSpeed();
      b.vx = Math.sin(a) * sp;
      b.vy = -Math.cos(a) * sp;
      b.stuck = false;
      did = true;
    }
    if (did) Sound.launch();
    return did;
  }

  function skipIntro() {
    if (!S || S.phase !== 'intro') return;
    for (const br of S.bricks) br.pop = 1;
    S.phase = 'play';
    S.phaseT = 0;
  }

  /* ---------------- helpers ---------------- */
  function currentSpeed() {
    return S.baseSpeed * (1 + Math.min(0.4, 0.006 * S.sinceLife));
  }

  function shake(n) {
    if (!settings.shake || REDUCED_MOTION) return;
    S.shake = Math.min(18, S.shake + n);
  }

  function addText(x, y, str, color, size, life) {
    S.texts.push({ x, y, text: str, color: color || FG, size: size || 16, t: 0, life: life || 0.9 });
  }

  // purely cosmetic randomness gets its own stream so effects never change gameplay
  const fxRng = mulberry32(0x9e3779b9);
  const frand = (a, b) => (b === undefined ? fxRng() * a : a + fxRng() * (b - a));

  function burst(x, y, color, n, power, fx) {
    if (S.parts.length > 600) return;
    const R = fx ? frand : rand;
    for (let i = 0; i < n; i++) {
      const a = R(TAU), sp = R(60, 220) * (power || 1);
      S.parts.push({
        x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp - 60,
        s: R(3, 7), c: color, t: 0, life: R(0.5, 1.1), rot: R(TAU), vr: R(-8, 8),
      });
    }
  }

  function sparks(x, y, color, n) {
    if (S.parts.length > 600) return;
    for (let i = 0; i < n; i++) {
      const a = frand(TAU), sp = frand(260, 520);
      S.parts.push({ x, y, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, s: frand(1.5, 2.5), c: color, t: 0, life: frand(0.18, 0.35), rot: 0, vr: 0, spark: true });
    }
  }

  function impact(br, color) {
    S.rings.push({ x: br.x + CELL / 2, y: br.y + CELL / 2, c: color, t: 0, life: 0.22, r: 0, box: true });
  }

  function ring(x, y, color, r) {
    S.rings.push({ x, y, c: color, t: 0, life: 0.45, r: r || 46 });
  }

  function weightedPowerup() {
    const keys = Object.keys(POWERUPS);
    let tot = 0;
    for (const k of keys) tot += POWERUPS[k].weight;
    let r = Math.random() * tot;
    for (const k of keys) { r -= POWERUPS[k].weight; if (r <= 0) return k; }
    return keys[0];
  }

  function spawnCapsule(x, y, type) {
    if (S.caps.length >= MAX_FALLING) return false;
    S.caps.push({ x: clamp(x, FIELD_L + CAPSULE_W / 2, FIELD_R - CAPSULE_W / 2), y, vy: 120, type: type || weightedPowerup(), t: 0 });
    S.sinceDrop = 0;
    Sound.drop();
    return true;
  }

  /* ---------------- bricks ---------------- */
  function hitBrick(br, fire) {
    br.flash = 1;
    if (fire) br.hp = 0; else br.hp -= 1;
    const cx = br.x + CELL / 2, cy = br.y + CELL / 2;
    if (br.hp > 0) {
      addScore(5 * S.mult);
      Sound.brickHit(br.row, S.combo);
      burst(cx, cy, br.gold ? GOLD : theme.cells[clamp(br.hp, 1, 4)], 4, 0.6);
      sparks(cx, cy, '#ffffff', 2);
      impact(br, '#ffffff');
      shake(0.8);
      return;
    }
    breakBrick(br, fire);
  }

  function breakBrick(br, fire) {
    br.alive = false;
    S.alive--;
    S.broken++;
    S.combo++;
    S.comboT = COMBO_WINDOW;
    S.maxCombo = Math.max(S.maxCombo, S.combo);
    const newMult = Math.min(5, 1 + Math.floor(S.combo / 6));
    if (newMult > S.mult) S.hudPulse = 1;
    S.mult = newMult;
    const pts = 10 * br.day.count * S.mult + 25 * br.maxHp + (br.gold ? 500 : 0);
    addScore(pts);
    const cx = br.x + CELL / 2, cy = br.y + CELL / 2;
    const color = br.gold ? GOLD : theme.cells[br.lvl];
    addText(cx, br.y, '+' + fmt(pts), br.gold ? GOLD : lighten(color, 0.45), br.gold ? 24 : 16);
    burst(cx, cy, color, 8 + br.maxHp * 3, 1 + br.maxHp * 0.12);
    burst(cx, cy, lighten(color, 0.4), 3 + br.maxHp, 0.7, true);
    sparks(cx, cy, '#ffffff', 3 + (br.lvl >= 3 || br.gold ? 2 : 0));
    impact(br, lighten(color, 0.6));
    ring(cx, cy, color, br.gold ? 90 : 34 + br.maxHp * 6);
    shake(1.5 + br.maxHp * 0.8);
    if (fire) Sound.burn();
    if (br.gold) {
      Sound.gold();
      S.flash = Math.max(S.flash, 0.5);
      S.flashColor = null;
      const d = br.day;
      addText(W / 2, br.y + CELL + 44, `Best day: ${plural(d.count, 'contribution')} on ${prettyDate(d.date)}`, GOLD, 16, 2.6);
    } else {
      Sound.brickBreak(br.row, S.combo, br.maxHp);
    }
    S.sinceLife++;
    S.sinceDrop++;
    const chance = br.gold ? 1 : DROP_CHANCE[clamp(br.lvl, 0, 4)];
    if (S.alive > 0 && (br.gold || Math.random() < chance || S.sinceDrop >= PITY_DROP)) spawnCapsule(cx, cy);
    if (S.alive <= 0) lastBrick(cx, cy);
  }

  function addScore(pts) {
    S.run.score += pts;
    S.levelScore += pts;
  }

  function lastBrick(x, y) {
    S.phase = 'clearing';
    S.phaseT = 0;
    S.slowT = REDUCED_MOTION ? 0 : 0.9;
    S.flash = 1;
    S.flashColor = null;
    shake(10);
    for (let i = 0; i < 3; i++) ring(x, y, i ? theme.accent : '#ffffff', 120 + i * 80);
    burst(x, y, theme.accent, 40, 1.8);
    S.caps.length = 0;
    setTimeout(() => Sound.clear(), 250);
  }

  /* ---------------- power-ups ---------------- */
  function applyPowerup(type, x) {
    const p = POWERUPS[type];
    if (!p) return;
    Sound.powerup(type);
    ring(x, PADDLE_Y, p.color, 70);
    burst(x, PADDLE_Y, p.color, 14, 1);
    S.texts = S.texts.filter((tx) => !tx.callout);
    addText(W / 2, 770, p.tag + '!', p.color, 32, 1.3);
    addText(W / 2, 802, p.name, lighten(p.color, 0.5), 16, 1.3);
    S.texts[S.texts.length - 1].callout = S.texts[S.texts.length - 2].callout = true;
    ring(x, PADDLE_Y, '#ffffff', 40);
    if (!REDUCED_MOTION) { S.flash = Math.max(S.flash, 0.28); S.flashColor = p.color; }
    if (type === 'multi') {
      const add = [];
      for (const b of S.balls) {
        if (S.balls.length + add.length >= MAX_BALLS) break;
        if (b.stuck) { b.stuck = false; b.vx = 0; b.vy = -currentSpeed(); }
        for (const da of [-0.36, 0.36]) {
          if (S.balls.length + add.length >= MAX_BALLS) break;
          const c = Math.cos(da), s = Math.sin(da);
          add.push({ x: b.x, y: b.y, vx: b.vx * c - b.vy * s, vy: b.vx * s + b.vy * c, stuck: false, off: 0, trail: [], trailT: 0 });
        }
      }
      for (const nb of add) { fixAngle(nb); S.balls.push(nb); }
    } else if (type === 'fire') {
      S.fireT = FIRE_TIME;
    } else if (type === 'wide') {
      S.wideT = WIDE_TIME;
    } else if (type === 'life') {
      if (S.run.lives < MAX_LIVES) {
        S.run.lives++;
      } else {
        addScore(2000);
        addText(x, PADDLE_Y - 58, '+2,000', ROSE, 16, 1.2);
      }
    }
  }

  /* ---------------- physics ---------------- */
  function fixAngle(b) {
    const sp = Math.hypot(b.vx, b.vy) || currentSpeed();
    if (Math.abs(b.vy) < sp * MIN_VERT) {
      const sy = b.vy > 0 ? 1 : -1;
      b.vy = sy * sp * MIN_VERT;
      const sx = b.vx < 0 ? -1 : 1;
      b.vx = sx * Math.sqrt(Math.max(0, sp * sp - b.vy * b.vy));
    }
  }

  function normalize(b, sp) {
    const cur = Math.hypot(b.vx, b.vy);
    if (cur < 1e-6) { b.vx = 0; b.vy = -sp; return; }
    const k = sp / cur;
    b.vx *= k; b.vy *= k;
  }

  function collideBricks(b, fire) {
    const R = BALL_R;
    const c0 = Math.max(0, Math.floor((b.x - R - S.x0) / PITCH));
    const c1 = Math.min(S.cols - 1, Math.floor((b.x + R - S.x0) / PITCH));
    const r0 = Math.max(0, Math.floor((b.y - R - WALL_TOP) / PITCH));
    const r1 = Math.min(6, Math.floor((b.y + R - WALL_TOP) / PITCH));
    if (c1 < c0 || r1 < r0) return;
    let best = null;
    for (let c = c0; c <= c1; c++) {
      for (let r = r0; r <= r1; r++) {
        const br = S.grid[c * 7 + r];
        if (!br || !br.alive) continue;
        const cx = clamp(b.x, br.x, br.x + CELL), cy = clamp(b.y, br.y, br.y + CELL);
        const dx = b.x - cx, dy = b.y - cy;
        const d2 = dx * dx + dy * dy;
        if (d2 >= R * R) continue;
        if (fire) { hitBrick(br, true); continue; }
        let nx, ny, depth;
        if (d2 > 1e-9) {
          const d = Math.sqrt(d2);
          nx = dx / d; ny = dy / d; depth = R - d;
        } else {
          const L = b.x - br.x, Rt = br.x + CELL - b.x, T = b.y - br.y, B = br.y + CELL - b.y;
          const m = Math.min(L, Rt, T, B);
          if (m === T) { nx = 0; ny = -1; } else if (m === B) { nx = 0; ny = 1; } else if (m === L) { nx = -1; ny = 0; } else { nx = 1; ny = 0; }
          depth = m + R;
        }
        if (!best || depth > best.depth) best = { br, nx, ny, depth };
      }
    }
    if (!best) return;
    b.x += best.nx * best.depth;
    b.y += best.ny * best.depth;
    const vn = b.vx * best.nx + b.vy * best.ny;
    if (vn < 0) { b.vx -= 2 * vn * best.nx; b.vy -= 2 * vn * best.ny; }
    fixAngle(b);
    hitBrick(best.br, false);
  }

  function stepBall(b, dt, sp) {
    const px = S.paddle.x, pw = S.paddle.w;
    if (b.stuck) {
      b.off = clamp(b.off, -pw / 2 + 8, pw / 2 - 8);
      b.x = px + b.off;
      b.y = PADDLE_Y - BALL_R - 1;
      return true;
    }
    const prevY = b.y;
    b.x += b.vx * dt;
    b.y += b.vy * dt;
    if (b.x - BALL_R < FIELD_L) { b.x = FIELD_L + BALL_R; b.vx = Math.abs(b.vx); Sound.wall(); fixAngle(b); }
    else if (b.x + BALL_R > FIELD_R) { b.x = FIELD_R - BALL_R; b.vx = -Math.abs(b.vx); Sound.wall(); fixAngle(b); }
    if (b.y - BALL_R < FIELD_T) { b.y = FIELD_T + BALL_R; b.vy = Math.abs(b.vy); Sound.wall(); }

    // paddle
    if (b.vy > 0 && b.y + BALL_R >= PADDLE_Y && prevY + BALL_R <= PADDLE_Y + PADDLE_H * 0.6 &&
        b.x >= px - pw / 2 - BALL_R && b.x <= px + pw / 2 + BALL_R && S.phase !== 'dead') {
      const rel = clamp((b.x - px) / (pw / 2), -1, 1);
      const a = rel * MAX_BOUNCE;
      b.vx = Math.sin(a) * sp;
      b.vy = -Math.cos(a) * sp;
      b.y = PADDLE_Y - BALL_R - 0.5;
      Sound.paddle(rel);
      S.paddle.squash = 1;
      S.padGlow = 1;
      S.padHitX = b.x - px;
      S.aiAim = null;
    }

    if (S.alive > 0) collideBricks(b, S.fireT > 0);
    normalize(b, sp);
    return b.y - BALL_R < H + 10;
  }

  /* ---------------- AI (debug / attract) ---------------- */
  function foldX(x) {
    const L = FIELD_L + BALL_R, R = FIELD_R - BALL_R, span = R - L;
    let u = (x - L) % (2 * span);
    if (u < 0) u += 2 * span;
    if (u > span) u = 2 * span - u;
    return L + u;
  }
  function aiTarget() {
    let best = null, bestT = Infinity;
    for (const b of S.balls) {
      if (b.stuck || b.vy <= 0) continue;
      const t = (PADDLE_Y - BALL_R - b.y) / b.vy;
      if (t >= 0 && t < bestT) { bestT = t; best = b; }
    }
    if (best) {
      const x = foldX(best.x + best.vx * bestT);
      // aim: pick a live brick and offset the paddle so the bounce angle heads for it
      if (!S.aiAim || !S.aiAim.alive) {
        const live = S.bricks.filter((b) => b.alive);
        S.aiAim = live.length ? live[(Math.random() * live.length) | 0] : null;
      }
      let off = 0;
      if (S.aiAim) {
        const tx = S.aiAim.x + CELL / 2, ty = S.aiAim.y + CELL / 2;
        const a = clamp(Math.atan2(tx - x, PADDLE_Y - ty), -MAX_BOUNCE * 0.9, MAX_BOUNCE * 0.9);
        off = -(a / MAX_BOUNCE) * (S.paddle.w / 2) * 0.92;
      }
      return x + off;
    }
    let capsule = null;
    for (const c of S.caps) if (!capsule || c.y > capsule.y) capsule = c;
    if (capsule) return capsule.x;
    const up = S.balls.find((b) => !b.stuck);
    return up ? up.x : S.paddle.x;
  }

  /* ---------------- update ---------------- */
  function update(dt) {
    if (!S || S.done) return;
    S.t += dt;
    S.phaseT += dt;
    const P = S.paddle;
    for (const m of S.motes) {
      m.y += m.vy * dt; m.x += (m.vx + Math.sin(S.t * 0.7 + m.ph) * 6) * dt;
      if (m.y < FIELD_T) { m.y = H; m.x = frand(FIELD_L, FIELD_R); }
    }

    if (S.phase === 'intro') {
      for (const br of S.order) {
        if (br.pop === 0 && S.phaseT >= br.appear) {
          br.pop = 0.0001;
          Sound.tick(clamp(br.lvl * 3 + (6 - br.row), 0, 19));
        }
        if (br.pop > 0 && br.pop < 1) br.pop = Math.min(1, br.pop + dt / 0.25);
      }
      if (S.phaseT >= INTRO_TIME) skipIntro();
    }

    // paddle
    let target = P.x;
    if (input.ai) {
      const tx = aiTarget();
      target = P.x + clamp(tx - P.x, -1500 * dt, 1500 * dt);
      if (S.phase === 'play' && S.balls.some((b) => b.stuck)) {
        S.aiLaunchT += dt;
        if (S.aiLaunchT > 0.35) { S.aiLaunchT = 0; launch(); }
      }
    } else if (input.left || input.right) {
      target = P.x + ((input.right ? 1 : 0) - (input.left ? 1 : 0)) * 900 * dt;
    } else if (input.pointerX != null) {
      target = input.pointerX;
    }
    const tw = S.wideT > 0 ? PADDLE_WIDE : PADDLE_W;
    P.w += (tw - P.w) * Math.min(1, dt * 10);
    const direct = input.ai || input.left || input.right;
    const nx = direct ? target : P.x + (target - P.x) * Math.min(1, dt * 36);
    const clamped = clamp(nx, FIELD_L + P.w / 2, FIELD_R - P.w / 2);
    P.vx = (clamped - P.x) / dt;
    P.x = clamped;
    if (P.squash) P.squash = Math.max(0, P.squash - dt * 6);
    if (S.padGlow) S.padGlow = Math.max(0, S.padGlow - dt * 2.5);

    // timers
    if (S.fireT > 0) S.fireT = Math.max(0, S.fireT - dt);
    if (S.wideT > 0) S.wideT = Math.max(0, S.wideT - dt);
    if (S.comboT > 0) { S.comboT -= dt; if (S.comboT <= 0) { S.combo = 0; S.mult = 1; } }
    if (S.hudPulse > 0) S.hudPulse = Math.max(0, S.hudPulse - dt * 2);
    if (S.phase === 'play' && !S.balls.some((b) => b.stuck)) S.bannerA = Math.max(0, S.bannerA - dt * 2.5);

    // balls
    const sp = currentSpeed();
    for (let i = S.balls.length - 1; i >= 0; i--) {
      const b = S.balls[i];
      if (!stepBall(b, dt, sp)) { S.balls.splice(i, 1); continue; }
      b.trailT += dt;
      if (b.trailT >= 1 / 60) {
        b.trailT = 0;
        b.trail.push(b.x, b.y);
        if (b.trail.length > 24) b.trail.splice(0, 2);
        if (S.fireT > 0 && !b.stuck && S.parts.length < 500) {
          S.parts.push({ x: b.x + rand(-3, 3), y: b.y + rand(-3, 3), vx: rand(-30, 30), vy: rand(-60, -10), s: rand(2, 5), c: choice([POWERUPS.fire.color, GOLD, '#ff4d1a']), t: 0, life: rand(0.25, 0.5), rot: 0, vr: 0, ember: true });
        }
      }
    }

    // capsules
    for (let i = S.caps.length - 1; i >= 0; i--) {
      const c = S.caps[i];
      c.t += dt;
      c.vy = Math.min(260, c.vy + 60 * dt);
      c.y += c.vy * dt;
      if (S.phase !== 'dead' && c.y + CAPSULE_H / 2 >= PADDLE_Y && c.y - CAPSULE_H / 2 <= PADDLE_Y + PADDLE_H &&
          Math.abs(c.x - P.x) <= P.w / 2 + CAPSULE_W / 2) {
        S.caps.splice(i, 1);
        applyPowerup(c.type, c.x);
        continue;
      }
      if (c.y > H + 30) S.caps.splice(i, 1);
    }

    for (const br of S.bricks) if (br.flash > 0) br.flash = Math.max(0, br.flash - dt * 6);

    // effects
    for (let i = S.parts.length - 1; i >= 0; i--) {
      const p = S.parts[i];
      p.t += dt;
      if (p.t >= p.life) { S.parts.splice(i, 1); continue; }
      p.vy += (p.ember ? -40 : p.spark ? 0 : 620) * dt;
      p.vx *= 1 - dt * 1.5;
      p.x += p.vx * dt; p.y += p.vy * dt; p.rot += p.vr * dt;
    }
    for (let i = S.rings.length - 1; i >= 0; i--) { const r = S.rings[i]; r.t += dt; if (r.t >= r.life) S.rings.splice(i, 1); }
    for (let i = S.texts.length - 1; i >= 0; i--) { const tx = S.texts[i]; tx.t += dt; if (tx.t >= tx.life) S.texts.splice(i, 1); }
    S.shake = Math.max(0, S.shake - dt * 40);
    S.flash = Math.max(0, S.flash - dt * 1.6);

    // state transitions
    if (S.phase === 'play' && S.balls.length === 0) loseLife();
    else if (S.phase === 'dead' && S.phaseT > 1.1) {
      if (S.run.lives <= 0) {
        S.phase = 'over'; S.phaseT = 0;
        Sound.over();
      } else {
        S.phase = 'play'; S.phaseT = 0;
        newBall();
      }
    } else if (S.phase === 'over' && S.phaseT > 1.0) {
      S.done = true;
      if (cb.onOver) cb.onOver(result(false));
    } else if (S.phase === 'clearing' && S.phaseT > 1.7) {
      S.done = true;
      if (cb.onClear) cb.onClear(result(true));
    }
  }

  function loseLife() {
    S.run.lives--;
    S.livesLost++;
    S.phase = 'dead';
    S.phaseT = 0;
    S.sinceLife = 0;
    S.fireT = 0; S.wideT = 0;
    S.combo = 0; S.mult = 1; S.comboT = 0;
    S.caps.length = 0;
    Sound.lose();
    shake(14);
    S.flash = Math.max(S.flash, 0.35);
    S.flashColor = ROSE;
    const left = S.run.lives;
    addText(W / 2, 640, left > 0 ? (left === 1 ? 'Last ball!' : `${left} balls left`) : 'GAME OVER', left > 0 ? ROSE : FG, left > 0 ? 24 : 48, 1.6);
  }

  function result(cleared) {
    const L = S.level;
    const stars = !cleared ? 0 : S.livesLost === 0 ? 3 : S.livesLost === 1 ? 2 : 1;
    const clearBonus = cleared ? 500 + 20 * S.total : 0;
    const perfectBonus = cleared && S.livesLost === 0 ? 2000 : 0;
    const comboBonus = cleared ? S.maxCombo * 50 : 0;
    return {
      cleared, level: L, stars,
      levelScore: S.levelScore, score: S.run.score,
      bricks: S.broken, total: S.total, livesLost: S.livesLost, maxCombo: S.maxCombo,
      clearBonus, perfectBonus, comboBonus,
      time: (performance.now() - S.started) / 1000,
    };
  }

  /* ---------------- frame loop ---------------- */
  function frame(now) {
    raf = requestAnimationFrame(frame);
    let dt = (now - lastFrame) / 1000;
    lastFrame = now;
    if (!(dt > 0)) dt = 0;
    if (dt > 0.1) dt = 0.1;
    if (S && !paused) {
      let ts = 1;
      if (S.slowT > 0) { S.slowT -= dt; ts = 0.25; }
      ts *= timeScale;
      acc += dt * ts;
      let n = 0;
      const maxSteps = 60 * Math.max(1, Math.ceil(timeScale));
      while (acc >= STEP && n < maxSteps) { update(STEP); acc -= STEP; n++; }
      if (n >= maxSteps) acc = 0;
    }
    if (S) render();
  }

  /* ---------------- rendering ---------------- */
  function setFont(size, dots) { g.font = `${size}px ${dots ? FONT_DOTS : FONT}`; }

  function text(str, x, y, size, color, align, dots) {
    setFont(size, dots);
    g.textAlign = align || 'left';
    g.fillStyle = color;
    g.fillText(str, Math.round(x), Math.round(y));
  }

  function buildBackdrop() {
    const key = theme.name + '|' + scale.toFixed(3) + '|' + S.level.id;
    if (key === backdropKey && backdrop) return;
    backdropKey = key;
    backdrop = makeCanvas(W * scale, H * scale);
    const b = backdrop.getContext('2d');
    b.scale(scale, scale);
    const bg = b.createRadialGradient(W / 2, H * 0.38, 40, W / 2, H * 0.45, H * 0.8);
    bg.addColorStop(0, '#0f1626');
    bg.addColorStop(0.6, '#0a0f1b');
    bg.addColorStop(1, '#05080f');
    b.fillStyle = bg;
    b.fillRect(0, 0, W, H);
    // soft accent glow behind the brick wall
    const wallMid = WALL_TOP + 3.5 * PITCH;
    const wg = b.createRadialGradient(W / 2, wallMid, 20, W / 2, wallMid, W * 0.62);
    wg.addColorStop(0, rgba(theme.accent, 0.1));
    wg.addColorStop(1, rgba(theme.accent, 0));
    b.fillStyle = wg;
    b.fillRect(0, 0, W, H);
    b.fillStyle = 'rgba(255,255,255,0.022)';
    for (let y = FIELD_T + 12; y < 520; y += 23) for (let x = FIELD_L + 11; x < FIELD_R; x += 23) b.fillRect(x, y, 2, 2);
    // perspective floor grid filling the lower field
    {
      const hz = 540, vx = W / 2, floorB = H;
      b.save();
      b.beginPath(); b.rect(FIELD_L, hz, FIELD_R - FIELD_L, floorB - hz); b.clip();
      const fg = b.createLinearGradient(0, hz, 0, floorB);
      fg.addColorStop(0, rgba(theme.accent, 0));
      fg.addColorStop(1, rgba(theme.accent, 0.07));
      b.fillStyle = fg;
      b.fillRect(FIELD_L, hz, FIELD_R - FIELD_L, floorB - hz);
      b.lineWidth = 1;
      for (let i = -14; i <= 14; i++) {
        const xb = vx + i * 70;
        const lg = b.createLinearGradient(0, hz, 0, floorB);
        lg.addColorStop(0, rgba(theme.accent, 0));
        lg.addColorStop(1, rgba(theme.accent, 0.22));
        b.strokeStyle = lg;
        b.beginPath(); b.moveTo(vx + i * 6, hz); b.lineTo(xb, floorB); b.stroke();
      }
      for (let k = 1; k <= 12; k++) {
        const f = Math.pow(k / 12, 2.2);
        const y = hz + (floorB - hz) * f;
        b.strokeStyle = rgba(theme.accent, 0.03 + f * 0.17);
        b.beginPath(); b.moveTo(FIELD_L, y); b.lineTo(FIELD_R, y); b.stroke();
      }
      // horizon haze
      const hg = b.createLinearGradient(0, hz - 30, 0, hz + 40);
      hg.addColorStop(0, rgba(theme.accent, 0));
      hg.addColorStop(0.5, rgba(theme.accent, 0.06));
      hg.addColorStop(1, rgba(theme.accent, 0));
      b.restore();
      b.fillStyle = hg;
      b.fillRect(FIELD_L, hz - 30, FIELD_R - FIELD_L, 70);
    }
    // vignette
    const vg = b.createRadialGradient(W / 2, H / 2, H * 0.3, W / 2, H / 2, H * 0.75);
    vg.addColorStop(0, 'rgba(0,0,0,0)');
    vg.addColorStop(1, 'rgba(0,0,0,0.45)');
    b.fillStyle = vg;
    b.fillRect(0, 0, W, H);
    const rail = b.createLinearGradient(0, FIELD_T, 0, H);
    rail.addColorStop(0, rgba(theme.accent, 0.35));
    rail.addColorStop(1, rgba(theme.accent, 0.04));
    b.fillStyle = rail;
    b.fillRect(FIELD_L - 3, FIELD_T, 2, H - FIELD_T);
    b.fillRect(FIELD_R + 1, FIELD_T, 2, H - FIELD_T);
    b.fillStyle = rgba(theme.accent, 0.35);
    b.fillRect(FIELD_L - 3, FIELD_T - 2, FIELD_R - FIELD_L + 6, 2);
    const spr = Sprites.get(theme, scale);
    for (const gh of S.ghosts) b.drawImage(spr.ghost, gh.x, gh.y, CELL, CELL);
    b.font = `16px ${FONT}`;
    b.fillStyle = MUTED;
    b.textAlign = 'left';
    for (const m of S.level.months) b.fillText(m.label, S.x0 + m.col * PITCH, WALL_TOP - 14);
    b.textAlign = 'right';
    const dl = { 1: 'M', 3: 'W', 5: 'F' };
    for (const r in dl) b.fillText(dl[r], S.x0 - 10, WALL_TOP + r * PITCH + CELL / 2 + 6);
  }

  function drawBricks(spr) {
    const P = spr.pad;
    const SZ = CELL + P * 2;
    for (const br of S.bricks) {
      if (!br.alive || br.pop <= 0) continue;
      const img = br.gold ? spr.gold : spr.lv[clamp(br.hp, 1, 4)];
      if (br.pop < 1) {
        const sc = Math.max(0.01, ease.outBack(br.pop));
        g.save();
        g.translate(br.x + CELL / 2, br.y + CELL / 2);
        g.scale(sc, sc);
        g.drawImage(img, -CELL / 2 - P, -CELL / 2 - P, SZ, SZ);
        g.restore();
        continue;
      }
      g.drawImage(img, br.x - P, br.y - P, SZ, SZ);
      if (!br.gold && br.hp < br.maxHp) {
        const dmg = (br.maxHp - br.hp) / br.maxHp;
        g.drawImage(spr.cracks[dmg > 0.5 ? 2 : 1], br.x, br.y, CELL, CELL);
      }
      if (br.gold) {
        const lost = br.maxHp - br.hp;
        if (lost > 0) {
          roundRectPath(g, br.x, br.y, CELL, CELL, 7);
          g.fillStyle = `rgba(20,10,0,${lost * 0.11})`;
          g.fill();
        }
        const sh = (Math.sin(S.t * 3 + br.col) + 1) / 2;
        g.save();
        g.globalAlpha = 0.22 * sh;
        g.drawImage(spr.flash, br.x - P, br.y - P, SZ, SZ);
        g.restore();
        g.fillStyle = 'rgba(80,45,0,0.75)';
        for (let i = 0; i < br.hp; i++) g.fillRect(br.x + 5 + i * 5, br.y + CELL - 7, 3, 3);
        if (!REDUCED_MOTION) {
          // diagonal light sweep every ~2.4s
          const ph = (S.t % 2.4) / 2.4;
          if (ph < 0.45) {
            g.save();
            roundRectPath(g, br.x, br.y, CELL, CELL, 7);
            g.clip();
            const sx = br.x - CELL + (ph / 0.45) * CELL * 3;
            const sg = g.createLinearGradient(sx, br.y, sx + 16, br.y + CELL);
            sg.addColorStop(0, 'rgba(255,255,255,0)');
            sg.addColorStop(0.5, 'rgba(255,255,255,0.55)');
            sg.addColorStop(1, 'rgba(255,255,255,0)');
            g.fillStyle = sg;
            g.beginPath();
            g.moveTo(sx, br.y); g.lineTo(sx + 14, br.y); g.lineTo(sx - 6, br.y + CELL); g.lineTo(sx - 20, br.y + CELL);
            g.closePath(); g.fill();
            g.restore();
          }
          // orbiting sparkle
          const oa = S.t * 2.2;
          const ox = br.x + CELL / 2 + Math.cos(oa) * (CELL * 0.72), oy = br.y + CELL / 2 + Math.sin(oa) * (CELL * 0.72);
          g.fillStyle = rgba('#fff4c2', 0.6 + 0.4 * Math.sin(S.t * 9));
          starPath(g, ox, oy, 4, 1.6, 4);
          g.fill();
        }
      }
      if (br.flash > 0) {
        g.save();
        g.globalAlpha = br.flash * 0.85;
        g.drawImage(spr.flash, br.x - P, br.y - P, SZ, SZ);
        g.restore();
      }
    }
  }

  function drawPaddle() {
    const P = S.paddle;
    const sq = P.squash || 0;
    const w = P.w + sq * 8, hh = PADDLE_H - sq * 3;
    const x = P.x - w / 2, y = PADDLE_Y + sq * 1.5;
    const col = S.fireT > 0 ? POWERUPS.fire.color : theme.accent;
    g.save();
    if (S.phase === 'dead') g.globalAlpha = 0.4 + 0.3 * Math.sin(S.t * 30);
    // floor reflection
    const rf = g.createRadialGradient(P.x, PADDLE_Y + 30, 4, P.x, PADDLE_Y + 30, w * 0.8);
    rf.addColorStop(0, rgba(col, 0.16 + S.padGlow * 0.2));
    rf.addColorStop(1, rgba(col, 0));
    g.fillStyle = rf;
    g.fillRect(P.x - w, PADDLE_Y, w * 2, 70);
    // body: dark cartridge shell
    g.shadowColor = rgba(col, 0.6 + S.padGlow * 0.4);
    g.shadowBlur = 16 + S.padGlow * 14;
    const shell = g.createLinearGradient(0, y, 0, y + hh);
    shell.addColorStop(0, '#2a3342');
    shell.addColorStop(0.5, '#151b26');
    shell.addColorStop(1, '#0a0e15');
    fillRoundRect(g, x, y, w, hh, 6, shell);
    g.shadowBlur = 0;
    // glowing top strip
    const strip = g.createLinearGradient(0, y, 0, y + 6);
    strip.addColorStop(0, lighten(col, 0.6));
    strip.addColorStop(1, col);
    fillRoundRect(g, x + 3, y + 2, w - 6, 5, 2.5, strip);
    // end caps
    const capW = 10;
    for (const cx of [x, x + w - capW]) {
      const cg = g.createLinearGradient(0, y, 0, y + hh);
      cg.addColorStop(0, lighten(col, 0.35));
      cg.addColorStop(1, darken(col, 0.45));
      fillRoundRect(g, cx, y, capW, hh, 5, cg);
    }
    // vents
    g.fillStyle = 'rgba(255,255,255,0.07)';
    for (let vx = x + capW + 8; vx < x + w - capW - 8; vx += 6) g.fillRect(vx, y + hh - 7, 2, 4);
    // centre notch light
    const nA = 0.55 + S.padGlow * 0.45;
    fillRoundRect(g, P.x - 7, y + hh - 8, 14, 4, 2, rgba(lighten(col, 0.5), nA));
    // contact sweep
    if (S.padGlow > 0) {
      const hx = clamp(P.x + S.padHitX, x + 6, x + w - 6);
      const sw = g.createRadialGradient(hx, y + 3, 0, hx, y + 3, 30 + (1 - S.padGlow) * 40);
      sw.addColorStop(0, rgba('#ffffff', 0.8 * S.padGlow));
      sw.addColorStop(1, 'rgba(255,255,255,0)');
      g.fillStyle = sw;
      g.fillRect(x, y - 6, w, hh + 8);
    }
    if (S.wideT > 0) {
      const a = S.wideT < 2 ? (Math.sin(S.t * 20) + 1) / 2 : 1;
      const c = rgba(POWERUPS.wide.color, 0.9 * a);
      fillRoundRect(g, x - 3, y - 2, 12, hh + 4, 6, c);
      fillRoundRect(g, x + w - 9, y - 2, 12, hh + 4, 6, c);
    }
    g.restore();
  }

  function drawBalls(spr) {
    const fire = S.fireT > 0;
    const sp = fire ? spr.fire : spr.ball;
    const trailCol = fire ? POWERUPS.fire.color : theme.accent;
    for (const b of S.balls) {
      const tr = b.trail;
      const n = tr.length / 2;
      g.strokeStyle = trailCol;
      g.lineCap = 'round';
      for (let i = 1; i <= n; i++) {
        const k = i / n;
        const x0 = tr[(i - 1) * 2], y0 = tr[(i - 1) * 2 + 1];
        const x1 = i < n ? tr[i * 2] : b.x, y1 = i < n ? tr[i * 2 + 1] : b.y;
        if (Math.abs(x1 - x0) + Math.abs(y1 - y0) > 80) continue; // skip warps
        g.globalAlpha = k * k * 0.5;
        g.lineWidth = BALL_R * 2 * (0.15 + k * 0.75);
        g.beginPath(); g.moveTo(x0, y0); g.lineTo(x1, y1); g.stroke();
      }
      g.globalAlpha = 1;
      g.drawImage(sp.canvas, b.x - sp.r, b.y - sp.r, sp.r * 2, sp.r * 2);
    }
  }

  function drawEffects() {
    for (const p of S.parts) {
      const k = 1 - p.t / p.life;
      g.globalAlpha = k;
      g.fillStyle = p.c;
      if (p.spark) {
        g.strokeStyle = p.c;
        g.lineWidth = p.s;
        g.beginPath(); g.moveTo(p.x, p.y); g.lineTo(p.x - p.vx * 0.03, p.y - p.vy * 0.03); g.stroke();
      } else if (p.ember) {
        g.beginPath(); g.arc(p.x, p.y, Math.max(0.1, p.s * k), 0, TAU); g.fill();
      } else {
        g.save();
        g.translate(p.x, p.y);
        g.rotate(p.rot);
        g.fillRect(-p.s / 2, -p.s / 2, p.s, p.s);
        g.restore();
      }
    }
    for (const r of S.rings) {
      const k = r.t / r.life;
      if (r.box) {
        const grow = 4 + k * 10;
        g.globalAlpha = (1 - k) * 0.9;
        g.strokeStyle = r.c;
        g.lineWidth = 2;
        roundRectPath(g, r.x - CELL / 2 - grow, r.y - CELL / 2 - grow, CELL + grow * 2, CELL + grow * 2, 9);
        g.stroke();
        continue;
      }
      g.globalAlpha = (1 - k) * 0.8;
      g.strokeStyle = r.c;
      g.lineWidth = 4 * (1 - k) + 1;
      g.beginPath();
      g.arc(r.x, r.y, 6 + r.r * ease.outCubic(k), 0, TAU);
      g.stroke();
    }
    g.globalAlpha = 1;
  }

  function drawTexts() {
    g.textAlign = 'center';
    for (const tx of S.texts) {
      const k = tx.t / tx.life;
      g.globalAlpha = k < 0.7 ? 1 : 1 - (k - 0.7) / 0.3;
      const y = Math.round(tx.y - ease.outCubic(Math.min(1, k * 1.4)) * 36);
      const half = Math.min(W / 2 - 16, tx.text.length * tx.size * 0.4);
      const x = Math.round(clamp(tx.x, 16 + half, W - 16 - half));
      setFont(tx.size);
      g.fillStyle = 'rgba(0,0,0,0.6)';
      g.fillText(tx.text, x + 2, y + 2);
      g.fillStyle = tx.color;
      g.fillText(tx.text, x, y);
    }
    g.globalAlpha = 1;
  }

  function drawHUD() {
    const hud = g.createLinearGradient(0, 0, 0, HUD_H);
    hud.addColorStop(0, 'rgba(8,12,22,0.97)');
    hud.addColorStop(1, 'rgba(8,12,22,0.85)');
    g.fillStyle = hud;
    g.fillRect(0, 0, W, HUD_H);
    g.fillStyle = rgba(theme.accent, 0.18);
    g.fillRect(0, HUD_H - 1, W, 1);

    // score rolls up toward its target
    const target = S.run.score;
    if (S.scoreShown < target) S.scoreShown = Math.min(target, S.scoreShown + Math.max(1, Math.ceil((target - S.scoreShown) * 0.18)));
    else S.scoreShown = target;
    text('SCORE', 24, 24, 16, MUTED);
    const sc = 1 + S.hudPulse * 0.1;
    g.save();
    g.translate(24, 54);
    g.scale(sc, sc);
    g.shadowColor = rgba(theme.accent, 0.7);
    g.shadowBlur = 10 + S.hudPulse * 12;
    text(fmt(Math.round(S.scoreShown)), 0, 0, 24, lighten(theme.accent, 0.55), 'left', true);
    g.restore();

    text(S.level.title, W / 2, 30, 16, FG, 'center');
    text(S.level.kind === 'boss' ? S.level.range : S.level.range + ' ' + S.level.year, W / 2, 52, 16, MUTED, 'center');

    // balls in reserve as little glowing balls
    text('BALLS', W - 24, 24, 16, MUTED, 'right');
    const lives = Math.max(0, S.run.lives);
    const shown = Math.min(lives, 7);
    g.save();
    g.shadowColor = rgba(ROSE, 0.8);
    g.shadowBlur = 8;
    for (let i = 0; i < shown; i++) {
      const cx = W - 24 - 7 - i * 18, cy = 46;
      const bg = g.createRadialGradient(cx - 2, cy - 2, 0, cx, cy, 7);
      bg.addColorStop(0, '#ffffff');
      bg.addColorStop(0.5, ROSE);
      bg.addColorStop(1, darken(ROSE, 0.35));
      g.fillStyle = bg;
      g.beginPath(); g.arc(cx, cy, 6.5, 0, TAU); g.fill();
    }
    g.restore();
    if (!lives) text('–', W - 24, 54, 24, ROSE, 'right');

    // progress bar with glowing head
    const pr = S.total ? S.broken / S.total : 0;
    const pw = FIELD_R - FIELD_L;
    g.fillStyle = 'rgba(255,255,255,0.06)';
    g.fillRect(FIELD_L, HUD_H + 2, pw, 4);
    const pg = g.createLinearGradient(FIELD_L, 0, FIELD_L + pw * pr, 0);
    pg.addColorStop(0, darken(theme.accent, 0.3));
    pg.addColorStop(1, theme.accent);
    g.fillStyle = pg;
    g.fillRect(FIELD_L, HUD_H + 2, pw * pr, 4);
    if (pr > 0) {
      const hx = FIELD_L + pw * pr;
      const hg = g.createRadialGradient(hx, HUD_H + 4, 0, hx, HUD_H + 4, 14);
      hg.addColorStop(0, rgba('#ffffff', 0.9));
      hg.addColorStop(0.3, rgba(theme.accent, 0.6));
      hg.addColorStop(1, rgba(theme.accent, 0));
      g.fillStyle = hg;
      g.fillRect(hx - 14, HUD_H - 10, 28, 28);
    }

    // combo meter: 5 segments, gold glow as the multiplier climbs
    if (S.mult > 1 && S.comboT > 0) {
      const a = Math.min(1, S.comboT * 2);
      g.globalAlpha = a;
      const segW = 18, gap = 4, n = 5, bw = n * segW + (n - 1) * gap;
      const bx0 = W - 24 - bw, by = 96;
      text(`×${S.mult}`, bx0 - 10, by + 8, 24, GOLD, 'right');
      g.save();
      for (let i = 0; i < n; i++) {
        const on = i < S.mult;
        g.shadowColor = on ? rgba(GOLD, 0.9) : 'transparent';
        g.shadowBlur = on ? 6 + S.mult * 2 : 0;
        fillRoundRect(g, bx0 + i * (segW + gap), by - 4, segW, 8, 3, on ? GOLD : 'rgba(255,255,255,0.08)');
      }
      g.restore();
      g.fillStyle = rgba(GOLD, 0.6);
      g.fillRect(bx0, by + 8, bw * (S.comboT / COMBO_WINDOW), 2);
      text('COMBO', bx0 + bw, by - 12, 16, rgba(GOLD, 0.75), 'right');
      g.globalAlpha = 1;
    }

    // power-up timers: icon in a radial countdown ring
    let bx = 24;
    const timers = [['fire', S.fireT, FIRE_TIME], ['wide', S.wideT, WIDE_TIME]];
    for (const [k, t, max] of timers) {
      if (t <= 0) continue;
      const p = POWERUPS[k];
      g.globalAlpha = t < 2 ? (Math.sin(S.t * 20) > 0 ? 1 : 0.35) : 1;
      const cx = bx + 16, cy = 934;
      fillRoundRect(g, bx, cy - 15, 96, 30, 15, rgba(p.color, 0.14));
      g.lineWidth = 3;
      g.strokeStyle = rgba(p.color, 0.25);
      g.beginPath(); g.arc(cx, cy, 12, 0, TAU); g.stroke();
      g.strokeStyle = p.color;
      g.beginPath(); g.arc(cx, cy, 12, -Math.PI / 2, -Math.PI / 2 + TAU * (t / max)); g.stroke();
      drawCapsuleIcon(g, k, cx, cy, 0.8);
      text(t.toFixed(1) + 's', bx + 86, cy + 6, 16, '#ffffff', 'right');
      g.globalAlpha = 1;
      bx += 108;
    }
    if (S.balls.length > 1) text(`${S.balls.length} balls`, W - 24, 941, 16, POWERUPS.multi.color, 'right');
  }

  const capFirst = (s) => s.charAt(0).toUpperCase() + s.slice(1);

  function drawBanner() {
    const a = S.phase === 'intro' ? Math.min(1, S.phaseT * 3) : S.bannerA;
    if (a > 0.01) {
      g.globalAlpha = a;
      const y = 580;
      g.fillStyle = 'rgba(5,8,15,0.55)';
      g.fillRect(0, y - 100, W, 228);
      text(S.level.kind === 'boss' ? 'BOSS LEVEL' : `LEVEL ${S.run.runIndex + 1}`, W / 2, y - 64, 16, theme.accent, 'center');
      text(S.level.title, W / 2, y, 48, FG, 'center', true);
      text(capFirst(S.level.sentence), W / 2, y + 40, 16, MUTED, 'center');
      text(`${plural(S.level.total, 'contribution')} · ${plural(S.total, 'brick')}`, W / 2, y + 68, 16, MUTED, 'center');
      if (S.level.best) text(`★ Best day: ${plural(S.level.best.count, 'contribution')} on ${prettyDate(S.level.best.date)}`, W / 2, y + 104, 16, GOLD, 'center');
      g.globalAlpha = 1;
    }
    if (S.phase === 'play' && !input.ai && S.balls.some((b) => b.stuck)) {
      g.globalAlpha = 0.45 + ((Math.sin(S.t * 5) + 1) / 2) * 0.55;
      text(IS_TOUCH ? 'Tap to launch' : 'Click or press Space to launch', W / 2, 856, 16, FG, 'center');
      g.globalAlpha = 1;
    }
  }

  function render() {
    if (!g || !S) return;
    const spr = Sprites.get(theme, scale);
    buildBackdrop();
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.drawImage(backdrop, 0, 0);
    g.setTransform(scale, 0, 0, scale, 0, 0);
    g.save();
    if (S.shake > 0) g.translate(rand(-S.shake, S.shake) * 0.5, rand(-S.shake, S.shake) * 0.5);
    for (const m of S.motes) {
      g.globalAlpha = m.a * (0.6 + 0.4 * Math.sin(S.t * 1.3 + m.ph));
      g.fillStyle = theme.accent;
      g.fillRect(m.x, m.y, m.s, m.s);
    }
    g.globalAlpha = 1;
    drawBricks(spr);
    for (const c of S.caps) drawCapsule(g, c.x, c.y, c.type, c.t);
    drawPaddle();
    drawBalls(spr);
    drawEffects();
    g.restore();
    drawBanner();
    drawTexts();
    drawHUD();
    if (S.flash > 0) {
      g.globalAlpha = Math.min(0.6, S.flash * 0.6);
      g.fillStyle = S.flashColor || '#ffffff';
      g.fillRect(0, 0, W, H);
      g.globalAlpha = 1;
    }
  }

  /* ---------------- public ---------------- */
  return {
    init, resize, start, stop, update, render,
    setPointer, nudge, setKey, launch,
    get running() { return !!S && !S.done; },
    get paused() { return paused; },
    get state() { return S; },
    pause() { if (S && !S.done && !paused) { paused = true; Sound.duck(true); } },
    resume() { if (paused) { paused = false; lastFrame = performance.now(); Sound.duck(false); } },
    setAI(on) { input.ai = !!on; },
    setSpeed(x) { timeScale = clamp(+x || 1, 0.1, 32); },
    get speed() { return timeScale; },
    get ai() { return input.ai; },
    /* debug */
    forceClear() {
      if (!S || S.phase === 'clearing' || S.done) return;
      skipIntro();
      for (const br of S.bricks.filter((b) => b.alive)) breakBrick(br, true);
    },
    spawnPowerup(type) { if (S) { if (S.caps.length >= MAX_FALLING) S.caps.shift(); spawnCapsule(S.paddle.x, PADDLE_Y - 200, type); } },
    givePowerup(type) { if (S) applyPowerup(type, S.paddle.x); },
    loseBall() { if (S && S.phase === 'play') S.balls.length = 0; },
  };
})();
