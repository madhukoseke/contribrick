/* ==========================================================================
   FX — canvas helpers, cached brick / ball sprites, capsules, identicons
   ========================================================================== */

function makeCanvas(w, hgt) {
  const c = document.createElement('canvas');
  c.width = Math.max(1, Math.ceil(w));
  c.height = Math.max(1, Math.ceil(hgt));
  return c;
}

/* Rounded rectangle path built from arcTo (ctx.roundRect is not everywhere yet). */
function roundRectPath(g, x, y, w, hgt, r) {
  r = Math.max(0, Math.min(r, w / 2, hgt / 2));
  g.beginPath();
  g.moveTo(x + r, y);
  g.arcTo(x + w, y, x + w, y + hgt, r);
  g.arcTo(x + w, y + hgt, x, y + hgt, r);
  g.arcTo(x, y + hgt, x, y, r);
  g.arcTo(x, y, x + w, y, r);
  g.closePath();
}

function fillRoundRect(g, x, y, w, hgt, r, fill) {
  roundRectPath(g, x, y, w, hgt, r);
  g.fillStyle = fill;
  g.fill();
}

/* Star path (used for gold sparkles and the clear-screen stars). */
function starPath(g, cx, cy, r1, r2, n) {
  n = n || 5;
  g.beginPath();
  for (let i = 0; i < n * 2; i++) {
    const r = i % 2 ? r2 : r1;
    const a = -Math.PI / 2 + (i * Math.PI) / n;
    const x = cx + Math.cos(a) * r, y = cy + Math.sin(a) * r;
    if (i) g.lineTo(x, y); else g.moveTo(x, y);
  }
  g.closePath();
}

/* ---------- sprite cache (rebuilt when theme or render scale changes) ---------- */
const BRICK_CELL = 38;   // logical brick size (matches CELL in the game)
const BRICK_PAD = 12;    // glow padding around each sprite (logical px)

const Sprites = (() => {
  let key = '';
  let set = null;

  function brick(fill, scale, opts) {
    opts = opts || {};
    const S = BRICK_CELL, P = BRICK_PAD;
    const c = makeCanvas((S + P * 2) * scale, (S + P * 2) * scale);
    const g = c.getContext('2d');
    g.scale(scale, scale);
    g.translate(P, P);
    const r = 7;
    // baked glow
    if (opts.glow) {
      g.save();
      g.shadowColor = rgba(opts.glowColor || fill, opts.glow);
      g.shadowBlur = (opts.blur || 10) * scale;
      fillRoundRect(g, 1, 1, S - 2, S - 2, r, fill);
      g.restore();
    }
    // body with a vertical sheen
    const grad = g.createLinearGradient(0, 0, 0, S);
    grad.addColorStop(0, lighten(fill, opts.sheen != null ? opts.sheen : 0.16));
    grad.addColorStop(0.55, fill);
    grad.addColorStop(1, darken(fill, 0.22));
    fillRoundRect(g, 0, 0, S, S, r, grad);
    // bottom bevel
    g.save();
    roundRectPath(g, 0, 0, S, S, r);
    g.clip();
    g.fillStyle = rgba('#000000', 0.22);
    g.fillRect(0, S - 5, S, 5);
    // top bevel highlight + side shading -> raised glassy tile
    g.fillStyle = rgba('#ffffff', opts.bevel != null ? opts.bevel : 0.18);
    g.fillRect(0, 0, S, 3);
    g.fillStyle = rgba('#000000', 0.1);
    g.fillRect(S - 3, 0, 3, S);
    // top-left gloss
    const gl = g.createLinearGradient(0, 0, S * 0.6, S * 0.6);
    gl.addColorStop(0, 'rgba(255,255,255,' + (opts.gloss != null ? opts.gloss : 0.22) + ')');
    gl.addColorStop(0.5, 'rgba(255,255,255,0)');
    g.fillStyle = gl;
    g.fillRect(0, 0, S, S);
    g.restore();
    // inner hairline
    roundRectPath(g, 1, 1, S - 2, S - 2, r - 1);
    g.lineWidth = 1;
    g.strokeStyle = rgba('#ffffff', opts.edge != null ? opts.edge : 0.12);
    g.stroke();
    if (opts.decor) opts.decor(g, S);
    return c;
  }

  function ballSprite(core, halo, scale) {
    const R = 30, BR = 9;
    const c = makeCanvas(R * 2 * scale, R * 2 * scale);
    const g = c.getContext('2d');
    g.scale(scale, scale);
    const rg = g.createRadialGradient(R, R, 0, R, R, R);
    rg.addColorStop(0, rgba(halo, 0.7));
    rg.addColorStop(0.32, rgba(halo, 0.28));
    rg.addColorStop(1, rgba(halo, 0));
    g.fillStyle = rg;
    g.fillRect(0, 0, R * 2, R * 2);
    const cg = g.createRadialGradient(R - 3, R - 3, 0, R, R, BR);
    cg.addColorStop(0, '#ffffff');
    cg.addColorStop(0.55, core);
    cg.addColorStop(1, mixHex(core, halo, 0.55));
    g.fillStyle = cg;
    g.beginPath(); g.arc(R, R, BR, 0, TAU); g.fill();
    g.strokeStyle = rgba('#ffffff', 0.5);
    g.lineWidth = 1;
    g.beginPath(); g.arc(R, R, BR - 0.5, 0, TAU); g.stroke();
    g.fillStyle = 'rgba(255,255,255,0.9)';
    g.beginPath(); g.arc(R - 3, R - 3.5, 2.2, 0, TAU); g.fill();
    return { canvas: c, r: R };
  }

  function build(th, scale) {
    const lv = [null];
    const glows = [0, 0.06, 0.32, 0.58, 0.85];
    for (let i = 1; i <= 4; i++) {
      lv.push(brick(th.cells[i], scale, { glow: glows[i], blur: 6 + i * 4, gloss: 0.1 + i * 0.05, edge: 0.05 + i * 0.04, bevel: 0.08 + i * 0.05 }));
    }
    const gold = brick(GOLD, scale, {
      glow: 0.9, blur: 18, sheen: 0.35, gloss: 0.4, edge: 0.35,
      decor(g, S) {
        g.fillStyle = 'rgba(255,255,255,0.92)';
        starPath(g, S / 2, S / 2 + 1, 9, 4);
        g.fill();
        g.strokeStyle = rgba('#7a4b00', 0.5);
        g.lineWidth = 1.5;
        g.stroke();
      },
    });
    const flash = brick('#ffffff', scale, { glow: 0.9, glowColor: '#ffffff', blur: 14, sheen: 0, gloss: 0, edge: 0 });
    const ghost = makeCanvas(BRICK_CELL * scale, BRICK_CELL * scale);
    {
      const g = ghost.getContext('2d');
      g.scale(scale, scale);
      fillRoundRect(g, 0, 0, BRICK_CELL, BRICK_CELL, 7, rgba(th.cells[0], 0.45));
      roundRectPath(g, 0.5, 0.5, BRICK_CELL - 1, BRICK_CELL - 1, 7);
      g.strokeStyle = 'rgba(255,255,255,0.045)';
      g.lineWidth = 1;
      g.stroke();
    }
    // crack overlays: [1] light damage, [2] heavy damage
    const cracks = [null];
    for (let k = 1; k <= 2; k++) {
      const c = makeCanvas(BRICK_CELL * scale, BRICK_CELL * scale);
      const g = c.getContext('2d');
      g.scale(scale, scale);
      roundRectPath(g, 0, 0, BRICK_CELL, BRICK_CELL, 7);
      g.clip();
      const rnd = mulberry32(1337 + k * 71);
      const lines = k === 1 ? 2 : 4;
      for (let L = 0; L < lines; L++) {
        let x = BRICK_CELL * (0.3 + rnd() * 0.4), y = BRICK_CELL * (0.3 + rnd() * 0.4);
        const a0 = rnd() * TAU;
        const pts = [[x, y]];
        for (let i = 0; i < 4; i++) {
          const a = a0 + (rnd() - 0.5) * 1.2;
          x += Math.cos(a) * (5 + rnd() * 6); y += Math.sin(a) * (5 + rnd() * 6);
          pts.push([x, y]);
        }
        for (const [col, w, off] of [['rgba(255,255,255,0.28)', 1, 1], ['rgba(0,0,0,0.55)', 1.6, 0]]) {
          g.beginPath();
          pts.forEach(([px, py], i) => (i ? g.lineTo(px + off, py + off) : g.moveTo(px + off, py + off)));
          g.strokeStyle = col; g.lineWidth = w; g.lineJoin = 'round'; g.stroke();
        }
      }
      g.fillStyle = `rgba(0,0,0,${0.06 * k})`;
      g.fillRect(0, 0, BRICK_CELL, BRICK_CELL);
      cracks.push(c);
    }
    return {
      pad: BRICK_PAD, lv, gold, flash, ghost, cracks,
      ball: ballSprite('#ffffff', th.accent, scale),
      fire: ballSprite('#fff1c2', POWERUPS.fire.color, scale),
    };
  }

  return {
    get(th, scale) {
      const k = th.name + '@' + scale.toFixed(3);
      if (k !== key) { set = build(th, scale); key = k; }
      return set;
    },
    reset() { key = ''; set = null; },
  };
})();

/* ---------- power-up capsule ---------- */
const CAPSULE_W = 46, CAPSULE_H = 22;

function drawCapsuleIcon(g, type, x, y, s) {
  g.save();
  g.translate(x, y);
  g.scale(s, s);
  g.fillStyle = '#ffffff';
  g.strokeStyle = '#ffffff';
  g.lineCap = 'round';
  g.lineJoin = 'round';
  if (type === 'multi') {
    for (const dx of [-6, 0, 6]) { g.beginPath(); g.arc(dx, 0, 2.6, 0, TAU); g.fill(); }
  } else if (type === 'fire') {
    g.beginPath();
    g.moveTo(0, -7);
    g.bezierCurveTo(5, -2, 6, 2, 4, 5);
    g.quadraticCurveTo(0, 8, -4, 5);
    g.bezierCurveTo(-6, 2, -4, -1, -2, -3);
    g.quadraticCurveTo(-1, 0, 0, 1);
    g.quadraticCurveTo(2, -3, 0, -7);
    g.fill();
  } else if (type === 'wide') {
    g.lineWidth = 2.2;
    g.beginPath(); g.moveTo(-8, 0); g.lineTo(8, 0); g.stroke();
    g.beginPath(); g.moveTo(-4.5, -3.5); g.lineTo(-8, 0); g.lineTo(-4.5, 3.5); g.stroke();
    g.beginPath(); g.moveTo(4.5, -3.5); g.lineTo(8, 0); g.lineTo(4.5, 3.5); g.stroke();
  } else if (type === 'life') {
    g.beginPath();
    g.moveTo(0, 6);
    g.bezierCurveTo(-8, 0, -6.5, -7, -2.5, -6);
    g.quadraticCurveTo(-0.8, -5.5, 0, -3.5);
    g.quadraticCurveTo(0.8, -5.5, 2.5, -6);
    g.bezierCurveTo(6.5, -7, 8, 0, 0, 6);
    g.fill();
  }
  g.restore();
}

/* Capsule centred at (x, y). t drives the shimmer. */
function drawCapsule(g, x, y, type, t, alpha) {
  const p = POWERUPS[type];
  if (!p) return;
  const w = CAPSULE_W, hh = CAPSULE_H;
  g.save();
  g.globalAlpha = alpha == null ? 1 : alpha;
  g.translate(x, y);
  g.shadowColor = rgba(p.color, 0.8);
  g.shadowBlur = 14;
  const grad = g.createLinearGradient(0, -hh / 2, 0, hh / 2);
  grad.addColorStop(0, lighten(p.color, 0.35));
  grad.addColorStop(0.5, p.color);
  grad.addColorStop(1, darken(p.color, 0.35));
  fillRoundRect(g, -w / 2, -hh / 2, w, hh, hh / 2, grad);
  g.shadowBlur = 0;
  // moving glint
  g.save();
  roundRectPath(g, -w / 2, -hh / 2, w, hh, hh / 2);
  g.clip();
  const gx = ((t * 70) % (w * 2.4)) - w * 1.2;
  const glint = g.createLinearGradient(gx - 10, 0, gx + 10, 0);
  glint.addColorStop(0, 'rgba(255,255,255,0)');
  glint.addColorStop(0.5, 'rgba(255,255,255,0.55)');
  glint.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = glint;
  g.fillRect(-w / 2, -hh / 2, w, hh);
  g.fillStyle = 'rgba(255,255,255,0.25)';
  g.fillRect(-w / 2 + 8, -hh / 2 + 3, w - 16, 2);
  g.restore();
  roundRectPath(g, -w / 2 + 0.5, -hh / 2 + 0.5, w - 1, hh - 1, hh / 2);
  g.strokeStyle = 'rgba(255,255,255,0.45)';
  g.lineWidth = 1;
  g.stroke();
  g.shadowColor = 'rgba(0,0,0,0.45)';
  g.shadowBlur = 3;
  drawCapsuleIcon(g, type, 0, 0, 1);
  g.restore();
}

/* Small standalone capsule image for DOM legends. */
function capsuleDataURL(type) {
  const s = 2;
  const c = makeCanvas((CAPSULE_W + 24) * s, (CAPSULE_H + 24) * s);
  const g = c.getContext('2d');
  g.scale(s, s);
  drawCapsule(g, (CAPSULE_W + 24) / 2, (CAPSULE_H + 24) / 2, type, 0.3);
  return c.toDataURL();
}

/* ---------- identicon (GitHub-style 5x5 mirrored) for demo / missing avatars ---------- */
function identicon(login, size) {
  size = size || 160;
  const hsh = hashStr((login || '').toLowerCase());
  const rng = mulberry32(hsh);
  const hue = Math.floor(rng() * 360);
  const c = makeCanvas(size, size);
  const g = c.getContext('2d');
  g.fillStyle = '#f0f0f0';
  g.fillRect(0, 0, size, size);
  g.fillStyle = `hsl(${hue}, ${45 + Math.floor(rng() * 25)}%, ${45 + Math.floor(rng() * 15)}%)`;
  const pad = size * 0.08, cell = (size - pad * 2) / 5;
  for (let y = 0; y < 5; y++) {
    for (let x = 0; x < 3; x++) {
      if (rng() < 0.5) {
        g.fillRect(Math.floor(pad + x * cell), Math.floor(pad + y * cell), Math.ceil(cell), Math.ceil(cell));
        g.fillRect(Math.floor(pad + (4 - x) * cell), Math.floor(pad + y * cell), Math.ceil(cell), Math.ceil(cell));
      }
    }
  }
  return c.toDataURL();
}
