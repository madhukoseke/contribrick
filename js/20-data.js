/* ==========================================================================
   Data — fetch contribution calendars and turn them into levels
   ========================================================================== */

const CONTRIB_API = 'https://github-contributions-api.jogruber.de/v4/';
const GITHUB_GQL = 'https://api.github.com/graphql';
const DEMO_LOGIN = 'rubber-duck';
const USERNAME_RE = /^[a-z\d](?:[a-z\d]|-(?=[a-z\d])){0,38}$/i;

class GraphError extends Error {
  constructor(kind, detail) {
    super(kind + (detail ? ': ' + detail : ''));
    this.kind = kind;       // notfound | empty | network | service | ratelimit | auth
    this.detail = detail || '';
  }
}

async function getJSON(url, opts, timeoutMs) {
  const ctl = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = setTimeout(() => ctl && ctl.abort(), timeoutMs || 20000);
  let res;
  try {
    res = await fetch(url, Object.assign({}, opts || {}, ctl ? { signal: ctl.signal } : {}));
  } catch (e) {
    throw new GraphError('network', e && e.name === 'AbortError' ? 'timeout' : 'unreachable');
  } finally {
    clearTimeout(timer);
  }
  let body = null;
  try { body = await res.json(); } catch (e) { body = null; }
  return { ok: res.ok, status: res.status, body };
}

/* Public, token-free source: github-contributions-api (scrapes the public profile graph). */
async function fetchPublicGraph(login) {
  const base = CONTRIB_API + encodeURIComponent(login);
  let r = null, firstErr = null;
  try { r = await getJSON(base + '?y=all', null, 25000); } catch (e) { firstErr = e; }
  if (!r || r.status >= 500) {
    // the all-years request is heavier; fall back to the rolling last year
    try { r = await getJSON(base + '?y=last', null, 15000); }
    catch (e) { if (!r) throw firstErr || e; }
  }
  const apiMsg = r.body && typeof r.body.error === 'string' ? r.body.error : '';
  if (r.status === 404 || /not\s*found|does not exist|no such user/i.test(apiMsg)) throw new GraphError('notfound', apiMsg);
  if (r.status === 429) throw new GraphError('ratelimit', apiMsg);
  if (!r.ok) throw new GraphError('service', apiMsg || 'HTTP ' + r.status);
  if (!r.body || !Array.isArray(r.body.contributions)) throw new GraphError('service', 'unexpected response');
  return { login, days: r.body.contributions, source: 'public' };
}

/* Official source: GitHub GraphQL API with a personal token (kept in memory only). */
async function fetchGraphQLGraph(login, token) {
  const gql = async (query, variables) => {
    const r = await getJSON(GITHUB_GQL, {
      method: 'POST',
      headers: { Authorization: 'bearer ' + token, 'Content-Type': 'application/json' },
      body: JSON.stringify({ query, variables }),
    }, 25000);
    if (r.status === 401 || r.status === 403) throw new GraphError('auth', 'HTTP ' + r.status);
    if (!r.ok || !r.body) throw new GraphError('service', 'HTTP ' + r.status);
    if (r.body.errors && r.body.errors.length) {
      const msg = r.body.errors[0].message || '';
      if (/could not resolve to a user/i.test(msg)) throw new GraphError('notfound', msg);
      if (!r.body.data || !r.body.data.user) throw new GraphError('service', msg);
    }
    return r.body.data;
  };
  const d1 = await gql('query($login:String!){user(login:$login){login name avatarUrl contributionsCollection{contributionYears}}}', { login });
  if (!d1 || !d1.user) throw new GraphError('notfound', '');
  const years = (d1.user.contributionsCollection.contributionYears || []).slice(0, 20);
  if (!years.length) return { login: d1.user.login, name: d1.user.name, avatar: d1.user.avatarUrl, days: [], source: 'graphql' };
  const fields = years.map((y) =>
    `y${y}:contributionsCollection(from:"${y}-01-01T00:00:00Z",to:"${y}-12-31T23:59:59Z"){contributionCalendar{weeks{contributionDays{date contributionCount contributionLevel}}}}`
  ).join(' ');
  const d2 = await gql(`query($login:String!){user(login:$login){${fields}}}`, { login });
  const LV = { NONE: 0, FIRST_QUARTILE: 1, SECOND_QUARTILE: 2, THIRD_QUARTILE: 3, FOURTH_QUARTILE: 4 };
  const days = [];
  for (const y of years) {
    const col = d2.user['y' + y];
    if (!col) continue;
    for (const w of col.contributionCalendar.weeks) {
      for (const d of w.contributionDays) days.push({ date: d.date, count: d.contributionCount, level: LV[d.contributionLevel] || 0 });
    }
  }
  return { login: d1.user.login, name: d1.user.name, avatar: d1.user.avatarUrl, days, source: 'graphql' };
}

/* Offline demo: a believable, deterministic graph seeded by the username. */
function demoGraph(login) {
  const seed = hashStr((login || DEMO_LOGIN).toLowerCase()) || 7;
  const rng = mulberry32(seed);
  const end = utcFromISO(localTodayISO());
  const startYear = new Date(end).getUTCFullYear() - 2;
  const base = 0.4 + rng() * 0.28;
  const weekend = 0.2 + rng() * 0.45;
  const heat = 2.2 + rng() * 3.8;
  const phase = rng() * TAU;
  const days = [];
  let sprint = 0, vacation = 0;
  for (let t = Date.UTC(startYear, 0, 1); t <= end; t += DAY_MS) {
    const d = new Date(t);
    const yi = d.getUTCFullYear() - startYear;
    const dow = d.getUTCDay();
    let count = 0;
    if (vacation > 0) {
      vacation--;
    } else {
      if (rng() < 0.005) vacation = 3 + ((rng() * 12) | 0);
      if (sprint <= 0 && rng() < 0.025) sprint = 4 + ((rng() * 10) | 0);
      const growth = 0.6 + yi * 0.28;
      const season = 0.8 + 0.3 * Math.sin((d.getUTCMonth() / 12) * TAU + phase);
      let p = base * growth * season * (dow === 0 || dow === 6 ? weekend : 1);
      if (sprint > 0) { p = Math.min(0.97, p + 0.45); sprint--; }
      if (rng() < p) {
        count = Math.max(1, Math.round(-Math.log(1 - rng()) * heat * growth * (sprint > 0 ? 1.7 : 1)));
        if (rng() < 0.025) count += 12 + ((rng() * 30) | 0);
      }
    }
    days.push({ date: isoFromUTC(t), count, level: -1 });
  }
  return { login: login || DEMO_LOGIN, days, source: 'demo' };
}

/* GitHub-style quartile levels per calendar year (used when a source lacks levels). */
function assignLevels(days) {
  const byYear = new Map();
  for (const d of days) {
    const y = d.date.slice(0, 4);
    if (!byYear.has(y)) byYear.set(y, []);
    byYear.get(y).push(d);
  }
  for (const list of byYear.values()) {
    const nz = list.filter((d) => d.count > 0).map((d) => d.count).sort((a, b) => a - b);
    const q = (p) => (nz.length ? nz[Math.floor(p * (nz.length - 1))] : 0);
    const q1 = q(0.25), q2 = q(0.5), q3 = q(0.75);
    for (const d of list) d.level = d.count <= 0 ? 0 : d.count <= q1 ? 1 : d.count <= q2 ? 2 : d.count <= q3 ? 3 : 4;
  }
}

const colOf = (t, start, startDow) => Math.floor((Math.round((t - start) / DAY_MS) + startDow) / 7);

/* The 53-column graph of one calendar year, as on a GitHub profile. */
function yearGraph(Y) {
  const start = Date.UTC(Y.year, 0, 1);
  const startDow = new Date(start).getUTCDay();
  const totalCols = colOf(Date.UTC(Y.year, 11, 31), start, startDow) + 1;
  const cells = Y.days.map((d) => ({ col: colOf(d.t, start, startDow), row: d.dow, day: d }));
  const months = [];
  for (let m = 0; m < 12; m++) {
    const t = Date.UTC(Y.year, m, 1);
    let col = colOf(t, start, startDow);
    if (m > 0 && new Date(t).getUTCDay() > 3) col += 1;
    months.push({ col, label: MONTHS[m] });
  }
  // quarter column spans: a boundary week belongs to the quarter that owns most of its days
  const qStart = [0];
  for (let q = 2; q <= 4; q++) {
    const t = Date.UTC(Y.year, (q - 1) * 3, 1);
    qStart.push(colOf(t, start, startDow) + (new Date(t).getUTCDay() > 3 ? 1 : 0));
  }
  qStart.push(totalCols);
  return { totalCols, cells, months, qStart, spans: [0, 1, 2, 3].map((i) => qStart[i + 1] - qStart[i]) };
}

function levelStats(cells) {
  let bricks = 0, total = 0, best = null;
  for (const c of cells) {
    if (c.day.count > 0) {
      bricks++; total += c.day.count;
      if (!best || c.day.count > best.count) best = c.day;
    }
  }
  return { bricks, total, best };
}

function quarterLevel(Y, q) {
  const start = Date.UTC(Y.year, (q - 1) * 3, 1);
  const end = Date.UTC(Y.year, q * 3, 1);
  const days = Y.days.filter((d) => d.t >= start && d.t < end);
  const startDow = new Date(start).getUTCDay();
  const cells = days.map((d) => ({ col: colOf(d.t, start, startDow), row: d.dow, day: d }));
  const cols = cells.length ? Math.max(...cells.map((c) => c.col)) + 1 : 0;
  const months = [];
  for (let m = 0; m < 3; m++) {
    const t = Date.UTC(Y.year, (q - 1) * 3 + m, 1);
    if (!days.length || t > days[days.length - 1].t) break;
    let col = colOf(t, start, startDow);
    if (m > 0 && new Date(t).getUTCDay() > 3) col += 1;
    if (col < cols) months.push({ col, label: MONTHS[(q - 1) * 3 + m] });
  }
  const st = levelStats(cells);
  const m0 = (q - 1) * 3;
  return {
    id: `${Y.year}-Q${q}`, kind: 'quarter', year: Y.year, q,
    title: `Q${q} ${Y.year}`, short: `Q${q}`,
    range: `${MONTHS[m0]} – ${MONTHS[m0 + 2]}`,
    sentence: `${MONTHS_LONG[m0]} to ${MONTHS_LONG[m0 + 2]} ${Y.year}`,
    cells, cols, months,
    bricks: st.bricks, total: st.total, best: st.best,
    state: !days.length ? 'future' : st.bricks ? 'ok' : 'empty',
  };
}

function bossLevel(Y) {
  const weeks = new Map();
  for (const c of Y.graph.cells) {
    if (!weeks.has(c.col)) weeks.set(c.col, []);
    weeks.get(c.col).push(c.day);
  }
  const ranked = Array.from(weeks.entries())
    .map(([col, ds]) => ({ col, ds, total: ds.reduce((s, d) => s + d.count, 0) }))
    .filter((w) => w.total > 0)
    .sort((a, b) => b.total - a.total || a.col - b.col)
    .slice(0, 13)
    .sort((a, b) => a.col - b.col);
  if (ranked.length < 4) return null;
  const cells = [];
  const months = [];
  let lastM = -1;
  ranked.forEach((w, i) => {
    for (const d of w.ds) cells.push({ col: i, row: d.dow, day: d });
    const m = +w.ds[0].date.slice(5, 7) - 1;
    if (m !== lastM) { months.push({ col: i, label: MONTHS[m] }); lastM = m; }
  });
  const st = levelStats(cells);
  return {
    id: `${Y.year}-best`, kind: 'boss', year: Y.year, q: 5,
    title: `Best of ${Y.year}`, short: 'Best of',
    range: `${ranked.length} strongest weeks`,
    sentence: `your ${ranked.length} strongest weeks of ${Y.year}`,
    cells, cols: ranked.length, months,
    bricks: st.bricks, total: st.total, best: st.best,
    state: st.bricks ? 'ok' : 'empty',
  };
}

function buildModel(raw) {
  const today = localTodayISO();
  const map = new Map();
  let needLevels = false;
  for (const d of raw.days || []) {
    if (!d || typeof d.date !== 'string' || d.date.length < 10) continue;
    const date = d.date.slice(0, 10);
    if (date > today) continue;
    const count = Math.max(0, Math.floor(Number(d.count) || 0));
    let level = Math.floor(Number(d.level));
    if (count === 0) level = 0;
    else if (!(level >= 1 && level <= 4)) { needLevels = true; level = -1; }
    map.set(date, { date, count, level });
  }
  const days = Array.from(map.values()).sort((a, b) => (a.date < b.date ? -1 : a.date > b.date ? 1 : 0));
  if (needLevels) assignLevels(days);
  for (const d of days) { d.t = utcFromISO(d.date); d.dow = new Date(d.t).getUTCDay(); }

  const yearMap = new Map();
  for (const d of days) {
    const y = +d.date.slice(0, 4);
    if (!yearMap.has(y)) yearMap.set(y, { year: y, days: [], total: 0 });
    const Y = yearMap.get(y);
    Y.days.push(d); Y.total += d.count;
  }
  const years = Array.from(yearMap.values()).filter((Y) => Y.total > 0).sort((a, b) => b.year - a.year);
  const levels = [];
  for (const Y of years) {
    Y.graph = yearGraph(Y);
    Y.quarters = [1, 2, 3, 4].map((q) => quarterLevel(Y, q));
    Y.boss = bossLevel(Y);
    Y.playable = Y.quarters.filter((L) => L.state === 'ok');
    for (const L of Y.playable) levels.push(L);
    if (Y.boss) levels.push(Y.boss);
  }

  let total = 0, lastYear = 0, activeDays = 0, longest = 0, run = 0, prevT = null, best = null;
  const lastYearStart = utcFromISO(today) - 364 * DAY_MS;
  for (const d of days) {
    total += d.count;
    if (d.t >= lastYearStart) lastYear += d.count;
    if (d.count > 0) {
      activeDays++;
      run = prevT !== null && d.t - prevT === DAY_MS && run > 0 ? run + 1 : 1;
      if (run > longest) longest = run;
      if (!best || d.count > best.count) best = d;
    } else run = 0;
    prevT = d.t;
  }

  const login = raw.login;
  return {
    login,
    name: raw.name || '',
    source: raw.source,
    avatar: raw.source === 'demo' ? null : raw.avatar || `https://github.com/${encodeURIComponent(login)}.png?size=160`,
    years, levels,
    stats: { total, lastYear, activeDays, longest, best, firstYear: years.length ? years[years.length - 1].year : null },
    progressKey: 'contribrick:progress:' + (raw.source === 'demo' ? 'demo:' : '') + login.toLowerCase(),
  };
}

/* ---------- progress & unlocks ---------- */
function loadProgress(model) {
  const p = store.get(model.progressKey, null) || {};
  return { cleared: p.cleared || {}, hi: p.hi || 0 };
}
function saveProgress(model, progress) { store.set(model.progressKey, progress); }

function yearOf(model, level) { return model.years.find((Y) => Y.year === level.year); }

function isUnlocked(model, level, progress) {
  if (!level || level.state !== 'ok') return false;
  const Y = yearOf(model, level);
  if (!Y) return false;
  if (level.kind === 'boss') return Y.playable.every((L) => progress.cleared[L.id]);
  const i = Y.playable.indexOf(level);
  return i <= 0 || !!progress.cleared[Y.playable[i - 1].id];
}
function lockReason(model, level, progress) {
  const Y = yearOf(model, level);
  if (level.kind === 'boss') return `Clear every quarter of ${level.year} to unlock`;
  const i = Y.playable.indexOf(level);
  return i > 0 ? `Clear ${Y.playable[i - 1].short} first` : '';
}
function nextLevelAfter(model, level) {
  const i = model.levels.indexOf(level);
  return i >= 0 ? model.levels[i + 1] || null : null;
}
function suggestedLevel(model, Y, progress) {
  const list = Y.playable.concat(Y.boss ? [Y.boss] : []);
  return list.find((L) => isUnlocked(model, L, progress) && !progress.cleared[L.id]) ||
    list.find((L) => isUnlocked(model, L, progress)) || null;
}
