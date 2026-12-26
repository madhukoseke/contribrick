/* ==========================================================================
   UI — screens (title, loading, level select, game), overlays, input
   ========================================================================== */

const UI = (() => {
  const app = { screen: '', model: null, progress: null, year: null, level: null, run: null, token: '', login: '', lastLoad: null };
  let root = null;
  let toastTimer = 0;
  let resizeHandler = null;
  let loadSeq = 0;

  /* ---------------- shared bits ---------------- */
  function applyTheme() {
    const s = document.documentElement.style;
    s.setProperty('--accent', theme.accent);
    s.setProperty('--btn', theme.btn);
    s.setProperty('--btn-edge', theme.btnEdge);
    theme.cells.forEach((c, i) => s.setProperty('--c' + i, c));
    document.body.classList.toggle('crt', !!settings.crt);
  }

  function setTheme(key) {
    if (!THEMES[key]) return;
    settings.theme = key;
    saveSettings();
    theme = THEMES[key];
    Sprites.reset();
    applyTheme();
    Background.relayout();
  }

  function toast(msg) {
    const el = $('#toast');
    if (!el) return;
    el.textContent = msg;
    el.classList.add('show');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => el.classList.remove('show'), 2600);
  }

  function btn(label, opts) {
    opts = opts || {};
    const b = h('button', Object.assign({ type: 'button', class: 'btn ' + (opts.kind || 'secondary') }, opts.attrs || {}), label);
    if (opts.onclick) b.addEventListener('click', (e) => { Sound.ui(); opts.onclick(e); });
    return b;
  }

  function toggleButton(label, key, onChange) {
    const b = h('button', { type: 'button', class: 'toggle', 'aria-pressed': String(!!settings[key]) },
      h('span', { class: 'tog-dot', 'aria-hidden': 'true' }), label);
    b.addEventListener('click', () => {
      const on = !settings[key];
      if (key === 'sound') Sound.setSound(on);
      else if (key === 'music') { Sound.setMusic(on); if (on) Sound.startMusic(app.screen === 'game' ? 'game' : 'title'); }
      else { settings[key] = on; saveSettings(); }
      b.setAttribute('aria-pressed', String(on));
      if (onChange) onChange(on);
      Sound.ui();
    });
    return b;
  }

  function soundToggles(extra) {
    const wrap = h('div', { class: 'toggles' },
      toggleButton('Sound', 'sound'),
      toggleButton('Music', 'music'));
    if (extra) {
      wrap.appendChild(toggleButton('CRT', 'crt', () => applyTheme()));
      wrap.appendChild(toggleButton('Shake', 'shake'));
    }
    return wrap;
  }

  function show(screen, node) {
    app.screen = screen;
    if (resizeHandler) { window.removeEventListener('resize', resizeHandler); resizeHandler = null; }
    root.replaceChildren(node);
    document.body.dataset.screen = screen;
    const focusEl = node.querySelector('[data-autofocus]');
    if (focusEl && !IS_TOUCH) setTimeout(() => focusEl.focus(), 30);
  }

  function avatarImg(model, size) {
    const img = h('img', { class: 'avatar', width: size, height: size, alt: `${model.login}'s avatar` });
    const fallback = () => { img.src = identicon(model.login, 160); };
    if (model.avatar) { img.src = model.avatar; img.addEventListener('error', fallback, { once: true }); }
    else fallback();
    return img;
  }

  function starsText(n) {
    return h('span', { class: 'star-row', 'aria-label': `${n} of 3 stars` }, [0, 1, 2].map((i) => h('b', { class: i < n ? 'on' : '' }, '★')));
  }

  /* ---------------- high scores ---------------- */
  function loadScores() { return store.get('contribrick:scores', []) || []; }
  function recordScore(run, levelTitle) {
    if (!run || run.score <= 0) return false;
    const list = loadScores();
    const i = list.findIndex((s) => s.id === run.id);
    const entry = { id: run.id, login: run.login, demo: run.demo, score: run.score, level: levelTitle, date: localTodayISO() };
    if (i >= 0) { if (list[i].score >= run.score) return false; list[i] = entry; } else list.push(entry);
    list.sort((a, b) => b.score - a.score);
    const top = list.slice(0, 8);
    store.set('contribrick:scores', top);
    return top.some((s) => s.id === run.id) && top[0].id === run.id;
  }

  /* =====================================================================
     Title
     ===================================================================== */
  function showTitle(prefill) {
    Game.stop();
    const input = h('input', {
      id: 'user', name: 'user', type: 'text', autocomplete: 'off', autocapitalize: 'off', spellcheck: 'false',
      maxlength: '200', placeholder: 'username', 'aria-describedby': 'user-error', 'data-autofocus': true,
      value: prefill || app.login || '',
    });
    const err = h('p', { id: 'user-error', class: 'form-error', role: 'alert' });
    const tokenInput = h('input', { type: 'password', autocomplete: 'off', placeholder: 'ghp_…', 'aria-label': 'GitHub token', value: app.token });
    tokenInput.addEventListener('input', () => { app.token = tokenInput.value.trim(); });

    const form = h('form', { class: 'user-form', novalidate: true },
      h('label', { for: 'user', class: 'input-wrap' },
        h('span', { class: 'prefix' }, 'github.com/'),
        input),
      h('button', { type: 'submit', class: 'btn primary big' }, 'Start ▶'));
    form.addEventListener('submit', (e) => {
      e.preventDefault();
      const v = input.value.trim().replace(/^@/, '').replace(/^(?:https?:\/\/)?(?:www\.)?github\.com\//i, '').replace(/[/?#].*$/, '');
      if (!v) { err.textContent = 'Enter a GitHub username to build your levels.'; input.focus(); return; }
      if (!USERNAME_RE.test(v)) { err.textContent = 'That doesn’t look like a GitHub username.'; input.focus(); return; }
      err.textContent = '';
      Sound.confirm();
      startLoad(v, false);
    });

    const chips = h('div', { class: 'chips' }, h('span', { class: 'muted' }, 'Try'),
      ['torvalds', 'gaearon', 'sindresorhus'].map((u) => btn(u, { kind: 'chip', onclick: () => { input.value = u; startLoad(u, false); } })));

    const swatches = h('div', { class: 'swatches', role: 'radiogroup', 'aria-label': 'Color theme' },
      Object.keys(THEMES).map((k) => {
        const T = THEMES[k];
        const b = h('button', { type: 'button', class: 'swatch', role: 'radio', 'aria-checked': String(theme === T), title: T.name, 'aria-label': T.name },
          T.cells.slice(1).map((c) => h('i', { style: { background: c } })));
        b.addEventListener('click', () => {
          setTheme(k);
          $$('.swatch', swatches).forEach((s) => s.setAttribute('aria-checked', 'false'));
          b.setAttribute('aria-checked', 'true');
          Sound.ui();
        });
        return b;
      }));

    const scores = loadScores();
    const scoreList = h('section', { class: 'scores', 'aria-label': 'High scores' },
      h('h2', { class: 'label' }, 'High scores'),
      scores.length
        ? h('ol', null, scores.slice(0, 5).map((s, i) => h('li', null,
            h('span', { class: 'rank' }, String(i + 1)),
            h('span', { class: 'who' }, '@' + s.login + (s.demo ? ' (demo)' : '')),
            h('span', { class: 'pts' }, fmt(s.score)))))
        : h('p', { class: 'muted' }, 'No scores yet. Your graph is waiting.'));

    const logoSlot = h('div', { class: 'logo-slot', 'aria-hidden': 'true' });
    const node = h('main', { class: 'screen title-screen' },
      h('h1', { class: 'sr-only' }, 'Contribrick'),
      logoSlot,
      h('p', { class: 'tagline' }, 'Build more. Play more.'),
      h('p', { class: 'lede' }, 'Your GitHub contribution graph is the brick wall. Busy days are tougher bricks.'),
      form, err, chips,
      h('p', { class: 'demo-line' }, btn('No internet? Play a demo graph', { kind: 'link', onclick: () => startLoad(input.value.trim() || DEMO_LOGIN, true) })),
      h('p', { class: 'app-line' }, h('a', { href: 'https://apps.apple.com/app/contribrick/id6850547613', target: '_blank', rel: 'noopener' }, 'Get the free iPhone app')),
      h('div', { class: 'title-options' }, swatches, soundToggles(true)),
      h('details', { class: 'token' },
        h('summary', null, 'Use a GitHub token (optional)'),
        h('p', { class: 'muted' }, 'Reads the official GraphQL API instead of the public scraper. Kept in memory only, never stored.'),
        tokenInput),
      scoreList,
      h('p', { class: 'foot muted' }, IS_TOUCH ? 'Drag to move · tap to launch' : 'Mouse or ← → to move · Space to launch · P to pause · M to mute'),
      h('p', { class: 'foot muted' }, 'A fan project. Not affiliated with or endorsed by GitHub.'),
      ANALYTICS_ON ? h('p', { class: 'foot muted' }, 'Anonymous, cookie-free visit counts via GoatCounter. Usernames are not sent.') : null,
      h('p', { class: 'foot foot-links' },
        h('a', { href: 'privacy.html' }, 'Privacy'),
        h('a', { href: 'https://github.com/madhukoseke/contribrick', target: '_blank', rel: 'noopener' }, 'Source on GitHub')));
    show('title', node);
    Background.setMode('title', logoSlot);
    requestAnimationFrame(() => Background.relayout());
    Sound.setMusicMode('title');
  }

  /* =====================================================================
     Loading
     ===================================================================== */
  const LOAD_MSGS = [
    'git fetch origin --contributions',
    'Counting objects…',
    'Compressing commits into bricks…',
    'Resolving deltas…',
    'Rebasing your weekends…',
    'Squashing streaks…',
    'Checking out the best day…',
  ];

  function loadGrid() {
    const grid = h('div', { class: 'load-grid', 'aria-hidden': 'true' });
    const cells = [];
    for (let c = 0; c < 20; c++) for (let r = 0; r < 7; r++) {
      const el = h('i');
      el.style.gridColumn = String(c + 1);
      el.style.gridRow = String(r + 1);
      grid.appendChild(el);
      cells.push(el);
    }
    return { grid, cells };
  }

  async function startLoad(login, demo) {
    const seq = ++loadSeq;
    app.login = login;
    app.lastLoad = { login, demo };
    const { grid, cells } = loadGrid();
    const msg = h('p', { class: 'load-msg', 'aria-live': 'polite' }, LOAD_MSGS[0]);
    const node = h('main', { class: 'screen loading-screen' },
      grid,
      h('h2', { class: 'display' }, demo ? 'Generating a demo graph' : `Fetching @${login}`),
      msg,
      btn('Cancel', { kind: 'link', onclick: () => { loadSeq++; showTitle(login); } }));
    show('loading', node);
    Background.setMode('menu', null);

    let i = 0, mi = 0;
    const rng = mulberry32(hashStr(login));
    const order = cells.map((c, k) => k).sort((a, b) => (a % 7 + Math.floor(a / 7) * 7) - (b % 7 + Math.floor(b / 7) * 7));
    const anim = setInterval(() => {
      for (let k = 0; k < 3 && i < order.length; k++, i++) {
        const lv = rng() < 0.3 ? 0 : 1 + Math.floor(rng() * 4);
        cells[order[i]].style.background = theme.cells[lv];
        if (lv) cells[order[i]].classList.add('on');
      }
      if (i >= order.length) { i = 0; cells.forEach((c) => { c.style.background = ''; c.classList.remove('on'); }); }
    }, 40);
    const msgT = setInterval(() => { mi = (mi + 1) % LOAD_MSGS.length; msg.textContent = LOAD_MSGS[mi]; }, 900);

    const minWait = sleep(demo ? 700 : 900);
    let raw = null, error = null;
    try {
      if (demo) raw = demoGraph(login);
      else if (app.token) raw = await fetchGraphQLGraph(login, app.token);
      else raw = await fetchPublicGraph(login);
    } catch (e) {
      error = e instanceof GraphError ? e : new GraphError('network', String(e && e.message || e));
    }
    await minWait;
    clearInterval(anim); clearInterval(msgT);
    if (seq !== loadSeq) return;

    if (!error) {
      try {
        const model = buildModel(raw);
        if (!model.levels.length) error = new GraphError('empty');
        else return openModel(model);
      } catch (e) {
        console.error(e);
        error = new GraphError('service', 'could not read the graph');
      }
    }
    showLoadError(login, error);
  }

  function showLoadError(login, err) {
    const COPY = {
      notfound: [`No GitHub user called @${login}`, 'Check the spelling and try again.'],
      empty: [`@${login} has no public contributions yet`, 'Build more, then play more. Or take the demo graph for a spin.'],
      network: ['Couldn’t reach the contributions service', 'Check your connection, or play a demo graph offline.'],
      service: ['The contributions service is having a moment', 'Try again in a bit, add a GitHub token, or play a demo graph.'],
      ratelimit: ['Too many requests', 'Wait a minute and retry, or add a GitHub token.'],
      auth: ['GitHub rejected that token', 'Check the token (it needs read:user) or clear it to use the public graph.'],
    };
    const [title, body] = COPY[err.kind] || COPY.service;
    Sound.lose();
    const node = h('main', { class: 'screen loading-screen error' },
      h('div', { class: 'err-icon', 'aria-hidden': 'true' }, err.kind === 'notfound' ? '?' : '!'),
      h('h2', { class: 'display-sm' }, title),
      h('p', { class: 'muted' }, body),
      err.detail ? h('p', { class: 'detail' }, err.detail) : null,
      h('div', { class: 'btn-row' },
        err.kind !== 'notfound' && err.kind !== 'empty' ? btn('Retry', { kind: 'primary', attrs: { 'data-autofocus': true }, onclick: () => startLoad(login, false) }) : null,
        btn('Play demo graph', { kind: err.kind === 'notfound' || err.kind === 'empty' ? 'primary' : 'secondary', onclick: () => startLoad(login, true) }),
        btn('Back', { kind: 'secondary', onclick: () => showTitle(login) })));
    show('loading', node);
  }

  /* =====================================================================
     Level select (profile)
     ===================================================================== */
  function openModel(model) {
    app.model = model;
    app.progress = loadProgress(model);
    const Y = model.years[0];
    app.year = Y;
    app.level = suggestedLevel(model, Y, app.progress);
    showLevels();
  }

  function levelState(L) {
    const P = app.progress;
    if (L.state === 'future') return 'future';
    if (L.state === 'empty') return 'empty';
    if (!isUnlocked(app.model, L, P)) return 'locked';
    if (P.cleared[L.id]) return 'cleared';
    return 'open';
  }

  function showLevels() {
    Game.stop();
    const model = app.model, P = app.progress;
    const Y = app.year;
    if (!app.level || app.level.year !== Y.year) app.level = suggestedLevel(model, Y, P);
    const st = model.stats;

    const sourceLabel = { demo: 'Demo graph', public: 'Public graph', graphql: 'GitHub API' }[model.source] || '';
    const stat = (label, big, sub, cls) => h('div', { class: 'stat' + (cls ? ' ' + cls : '') },
      h('dt', null, label), h('dd', null, h('span', { class: 'big' }, big), sub ? h('span', { class: 'sub' }, sub) : null));
    const profile = h('aside', { class: 'profile' },
      h('div', { class: 'profile-head' },
        avatarImg(model, 72),
        h('div', { class: 'who' },
          model.name ? h('h2', { class: 'name' }, model.name) : null,
          h('p', { class: 'login' }, '@' + model.login),
          h('p', { class: 'badge' }, sourceLabel))),
      h('dl', { class: 'stats' },
        stat('Total', fmt(st.total), 'all time'),
        stat('Active days', fmt(st.activeDays)),
        stat('Best streak', fmt(st.longest), st.longest === 1 ? 'day' : 'days'),
        st.best ? stat('Best day', fmt(st.best.count), prettyDate(st.best.date, true)) : stat('Best day', '–'),
        stat('Cleared', String(Object.keys(P.cleared).length), `of ${plural(model.levels.length, 'level')}`),
        stat('High score', fmt(P.hi || 0), null, 'gold')));

    const years = h('nav', { class: 'years', 'aria-label': 'Years' },
      model.years.map((yy) => {
        const b = h('button', { type: 'button', class: 'year' + (yy === Y ? ' active' : ''), 'aria-current': yy === Y ? 'true' : null }, String(yy.year));
        b.addEventListener('click', () => { Sound.ui(); app.year = yy; app.level = suggestedLevel(model, yy, P); showLevels(); });
        return b;
      }));

    const heading = Y === model.years[0]
      ? h('h3', { class: 'graph-title' }, `${fmt(st.lastYear)} contributions in the last year`)
      : h('h3', { class: 'graph-title' }, `${fmt(Y.total)} contributions in ${Y.year}`);

    const graphWrap = h('div', { class: 'graph-wrap' });
    const graphCanvas = h('canvas', { class: 'year-graph', role: 'img', 'aria-label': `Contribution graph for ${Y.year}` });
    const tip = h('div', { class: 'tip', role: 'tooltip' });
    graphWrap.append(graphCanvas, tip);

    const GUTTER = 32;
    const quarters = h('div', { class: 'quarters', style: { gridTemplateColumns: Y.graph.spans.map((s) => s + 'fr').join(' ') } },
      Y.quarters.map((L) => quarterCard(L)));
    const boss = Y.boss ? bossCard(Y.boss) : null;

    const detail = h('div', { class: 'detail-card' });
    const main = h('section', { class: 'profile-main' },
      h('div', { class: 'main-head' }, heading, years),
      h('div', { class: 'graph-card' },
        graphWrap,
        h('div', { class: 'legend-row' },
          h('span', { class: 'muted' }, `${plural(Y.playable.length + (Y.boss ? 1 : 0), 'level')} built from ${Y.year}`),
          legend()),
        h('div', { class: 'level-cards', style: { paddingLeft: GUTTER + 'px' } }, quarters, boss)),
      detail);

    const node = h('main', { class: 'screen levels-screen' },
      h('header', { class: 'topbar' },
        btn('◀ Change user', { kind: 'link', onclick: () => showTitle(model.login) }),
        h('div', { class: 'brand' }, 'Contribrick'),
        soundToggles(false)),
      h('div', { class: 'profile-layout' }, profile, main));
    show('levels', node);
    Background.setMode('menu', null);
    Sound.setMusicMode('title');

    function quarterCard(L) {
      const s = levelState(L);
      const cleared = P.cleared[L.id];
      const b = h('button', { type: 'button', class: `qcard ${s}` + (app.level === L ? ' selected' : ''), 'aria-pressed': String(app.level === L), disabled: s === 'future' || s === 'empty' ? true : null },
        h('span', { class: 'qhead' }, h('span', { class: 'q' }, L.short), L.bricks ? thumb(L) : null),
        h('span', { class: 'range' }, L.range),
        cleared ? cardStars(cleared) : h('span', { class: 'meta' },
          s === 'future' ? 'Not yet' :
          s === 'empty' ? 'No contributions' :
          s === 'locked' ? ' Locked' :
          plural(L.bricks, 'brick')));
      b.addEventListener('click', () => selectLevel(L));
      return b;
    }

    function cardStars(cleared) {
      return h('span', { class: 'stars', role: 'img', 'aria-label': `${cleared.stars} of 3 stars` }, starsText(cleared.stars));
    }

    function thumb(L) {
      const cols = L.cols || 14, C = 4, G = 1;
      const c = h('canvas', { class: 'thumb', 'aria-hidden': 'true' });
      const dpr = Math.min(2, window.devicePixelRatio || 1);
      c.width = (cols * (C + G) - G) * dpr; c.height = (7 * (C + G) - G) * dpr;
      c.style.width = c.width / dpr + 'px'; c.style.height = c.height / dpr + 'px';
      const g = c.getContext('2d');
      if (!g) return c;
      g.scale(dpr, dpr);
      for (const cell of L.cells || []) {
        const lv = cell.day && cell.day.count > 0 ? clamp(cell.day.level || 1, 1, 4) : 0;
        g.fillStyle = L.best && cell.day === L.best ? GOLD : theme.cells[lv];
        g.fillRect(cell.col * (C + G), cell.row * (C + G), C, C);
      }
      return c;
    }

    function bossCard(L) {
      const s = levelState(L);
      const cleared = P.cleared[L.id];
      const b = h('button', { type: 'button', class: `qcard boss ${s}` + (app.level === L ? ' selected' : ''), 'aria-pressed': String(app.level === L) },
        h('span', { class: 'qhead' }, h('span', { class: 'q' }, '★ ' + L.title), thumb(L)),
        h('span', { class: 'range' }, cap(L.sentence)),
        cleared ? cardStars(cleared) : h('span', { class: 'meta' }, s === 'locked' ? ' ' + lockReason(model, L, P) : `${plural(L.bricks, 'brick')} · boss level`));
      b.addEventListener('click', () => selectLevel(L));
      return b;
    }

    // Cards only choose a level. The one Play button is in the detail card below.
    function selectLevel(L) {
      Sound.ui();
      app.level = L;
      $$('.qcard', node).forEach((c) => { c.classList.remove('selected'); c.setAttribute('aria-pressed', 'false'); });
      const all = Y.quarters.concat(Y.boss ? [Y.boss] : []);
      const cards = $$('.qcard', node);
      const idx = all.indexOf(L);
      if (cards[idx]) { cards[idx].classList.add('selected'); cards[idx].setAttribute('aria-pressed', 'true'); }
      renderDetail();
      drawGraph();
    }

    function renderDetail() {
      const L = app.level;
      if (!L) { detail.replaceChildren(h('p', { class: 'muted' }, 'Pick a level.')); return; }
      const s = levelState(L);
      const cleared = P.cleared[L.id];
      const playBtn = btn(s === 'cleared' ? 'Play again ▶' : 'Play ▶', { kind: 'primary big', attrs: { disabled: s === 'locked' ? true : null, 'data-autofocus': true }, onclick: () => play(L) });
      detail.replaceChildren(
        h('div', { class: 'detail-text' },
          h('p', { class: 'kicker' }, L.kind === 'boss' ? 'Boss level' : `Level · ${L.range} ${L.year}`),
          h('h3', { class: 'display-sm' }, L.title),
          h('p', { class: 'muted' }, `${plural(L.total, 'contribution')} → ${plural(L.bricks, 'brick')}` + (L.best ? ` · best day ${fmt(L.best.count)} on ${prettyDate(L.best.date)}` : '')),
          s === 'locked' ? h('p', { class: 'lock' }, ' ' + lockReason(model, L, P)) :
          cleared ? h('p', { class: 'gold' }, starsText(cleared.stars), `  Best ${fmt(cleared.score)}`) : null),
        playBtn);
    }

    /* year graph */
    const dayCol = new Map();
    for (const c of Y.graph.cells) dayCol.set(c.day, c);
    let geo = null, hover = null;

    function highlightCols() {
      const L = app.level;
      if (!L) return null;
      const set = new Set();
      if (L.kind === 'boss') { for (const c of L.cells) { const gc = dayCol.get(c.day); if (gc) set.add(gc.col); } }
      else { for (let c = Y.graph.qStart[L.q - 1]; c < Y.graph.qStart[L.q]; c++) set.add(c); }
      return set;
    }

    function drawGraph() {
      const w = graphWrap.clientWidth;
      if (!w) return;
      const cols = Y.graph.totalCols;
      const pitch = (w - GUTTER) / cols;
      const gap = Math.max(2, Math.round(pitch * 0.2));
      const cell = Math.max(3, pitch - gap);
      const top = 24;
      const hgt = Math.ceil(top + 7 * pitch);
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      graphCanvas.width = Math.round(w * dpr);
      graphCanvas.height = Math.round(hgt * dpr);
      graphCanvas.style.width = w + 'px';
      graphCanvas.style.height = hgt + 'px';
      const g = graphCanvas.getContext('2d');
      g.setTransform(dpr, 0, 0, dpr, 0, 0);
      g.clearRect(0, 0, w, hgt);
      g.font = `16px ${FONT}`;
      g.fillStyle = MUTED;
      g.textAlign = 'left';
      let labelEnd = 0;   // on narrow screens, skip month names that would overlap
      for (const m of Y.graph.months) {
        const x = GUTTER + m.col * pitch;
        if (x < labelEnd) continue;
        g.fillText(m.label, x, 16);
        labelEnd = x + g.measureText(m.label).width + 6;
      }
      g.textAlign = 'left';
      g.font = `8px ${FONT}`;
      for (const [r, lab] of [[1, 'Mon'], [3, 'Wed'], [5, 'Fri']]) g.fillText(lab, 0, top + r * pitch + cell / 2 + 3);
      const hl = highlightCols();
      const rr = Math.max(1, cell * 0.2);
      for (const c of Y.graph.cells) {
        const x = GUTTER + c.col * pitch, y = top + c.row * pitch;
        g.globalAlpha = hl && !hl.has(c.col) ? 0.35 : 1;
        fillRoundRect(g, x, y, cell, cell, rr, theme.cells[c.day.level]);
        if (hover === c) {
          g.globalAlpha = 1;
          roundRectPath(g, x - 1, y - 1, cell + 2, cell + 2, rr + 1);
          g.strokeStyle = FG;
          g.lineWidth = 1.5;
          g.stroke();
        }
      }
      g.globalAlpha = 1;
      geo = { pitch, cell, top };
    }

    function cellAt(ev) {
      if (!geo) return null;
      const r = graphCanvas.getBoundingClientRect();
      const x = ev.clientX - r.left - GUTTER, y = ev.clientY - r.top - geo.top;
      const col = Math.floor(x / geo.pitch), row = Math.floor(y / geo.pitch);
      if (col < 0 || row < 0 || row > 6) return null;
      return Y.graph.cells.find((c) => c.col === col && c.row === row) || null;
    }

    graphCanvas.addEventListener('pointermove', (ev) => {
      const c = cellAt(ev);
      if (c !== hover) { hover = c; drawGraph(); }
      if (!c) { tip.classList.remove('show'); return; }
      const d = c.day;
      tip.textContent = `${d.count ? plural(d.count, 'contribution') : 'No contributions'} on ${prettyDate(d.date)}`;
      const left = GUTTER + c.col * geo.pitch + geo.cell / 2;
      tip.style.left = clamp(left, 90, graphWrap.clientWidth - 90) + 'px';
      tip.style.top = geo.top + c.row * geo.pitch - 8 + 'px';
      tip.classList.add('show');
    });
    graphCanvas.addEventListener('pointerleave', () => { hover = null; tip.classList.remove('show'); drawGraph(); });
    graphCanvas.addEventListener('click', (ev) => {
      const c = cellAt(ev);
      if (!c) return;
      const q = Math.floor(+c.day.date.slice(5, 7) / 3.0001) + 1;
      const L = Y.quarters[clamp(q - 1, 0, 3)];
      if (L && L.state === 'ok') selectLevel(L);
    });

    renderDetail();
    requestAnimationFrame(drawGraph);
    resizeHandler = () => drawGraph();
    window.addEventListener('resize', resizeHandler);
  }

  const cap = (s) => s.charAt(0).toUpperCase() + s.slice(1);

  function legend() {
    return h('span', { class: 'legend', 'aria-label': 'Less to more contributions' },
      h('span', { class: 'muted' }, 'Less'),
      theme.cells.map((c) => h('i', { style: { background: c } })),
      h('span', { class: 'muted' }, 'More'));
  }

  /* =====================================================================
     Game screen
     ===================================================================== */
  let gameCanvas = null;
  let overlay = null;
  let cabinet = null;

  function newRun() {
    return { id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), score: 0, lives: 3, runIndex: 0, login: app.model.login, demo: app.model.source === 'demo' };
  }

  function play(L, keepRun) {
    if (!L || levelState(L) === 'locked') { if (L) toast(lockReason(app.model, L, app.progress)); return; }
    Sound.init();
    Sound.confirm();
    if (!keepRun || !app.run) app.run = newRun();
    app.level = L;
    showGame();
  }

  function showGame() {
    const L = app.level;
    track('level-start');
    gameCanvas = h('canvas', { class: 'game-canvas', 'aria-label': `Contribrick: ${L.title}. Use mouse or arrow keys to move the paddle.`, role: 'img' });
    overlay = h('div', { class: 'overlay', hidden: true });
    const pauseBtn = h('button', { type: 'button', class: 'pause-btn', 'aria-label': 'Pause' }, 'II');
    pauseBtn.addEventListener('click', (e) => { e.stopPropagation(); togglePause(); });
    cabinet = h('div', { class: 'cabinet' }, gameCanvas, pauseBtn, overlay);

    const left = h('aside', { class: 'side side-left' },
      h('p', { class: 'kicker' }, L.kind === 'boss' ? 'Boss level' : `Level ${app.run.runIndex + 1}`),
      h('h2', { class: 'display-sm' }, L.title),
      h('p', { class: 'muted' }, cap(L.sentence)),
      h('h3', { class: 'label' }, 'Brick strength'),
      h('ul', { class: 'strength' },
        [1, 2, 3, 4].map((lv) => h('li', null, h('i', { style: { background: theme.cells[lv] } }), `${plural(lv, 'hit')}`)),
        h('li', null, h('i', { class: 'goldcell' }), `Best day · ${L.kind === 'boss' ? 6 : 5} hits, drops a power-up`)),
      h('p', { class: 'muted small' }, 'Each hit dims a brick one shade, just like a quieter day.'),
      legend());
    const right = h('aside', { class: 'side side-right' },
      h('h3', { class: 'label' }, 'Power-ups'),
      h('ul', { class: 'powerups' }, Object.values(POWERUPS).map((p) =>
        h('li', null,
          h('img', { src: capsuleDataURL(p.key), alt: '', width: 70, height: 46 }),
          h('div', null, h('span', { class: 'pu-head' }, h('strong', { style: { color: p.color } }, p.name), h('span', { class: 'tag' }, p.tag)), h('span', { class: 'muted small' }, p.desc))))),
      h('h3', { class: 'label' }, 'Controls'),
      h('ul', { class: 'controls' },
        h('li', null, h('kbd', null, '← →'), ' or mouse: move'),
        h('li', null, h('kbd', null, 'Space'), ' or click: launch'),
        h('li', null, h('kbd', null, 'P'), ' pause · ', h('kbd', null, 'M'), ' mute')));

    const node = h('main', { class: 'screen game-screen' }, left, cabinet, right);
    show('game', node);
    Background.setMode('play', null);

    Game.init(gameCanvas);
    resizeHandler = fitGame;
    window.addEventListener('resize', resizeHandler);
    fitGame();
    bindGameInput();
    Sound.startMusic('game');
    Sound.setMusicMode('game');
    Game.start(app.model, L, app.run, { onClear, onOver });
  }

  function fitGame() {
    if (!cabinet) return;
    const vw = window.innerWidth, vh = window.innerHeight;
    const margin = vw < 600 ? 0 : 16;
    let ch = vh - margin * 2;
    let cw = ch * (W / H);
    if (cw > vw - margin * 2) { cw = vw - margin * 2; ch = cw * (H / W); }
    cw = Math.floor(cw); ch = Math.floor(ch);
    cabinet.style.width = cw + 'px';
    cabinet.style.height = ch + 'px';
    document.body.classList.toggle('wide', vw >= cw + 2 * 320);
    Game.resize(cw, ch, window.devicePixelRatio || 1);
  }

  function logicalX(ev) {
    const r = gameCanvas.getBoundingClientRect();
    return ((ev.clientX - r.left) / r.width) * W;
  }

  function bindGameInput() {
    let touchId = null, lastX = 0, downX = 0, downT = 0;
    gameCanvas.addEventListener('pointerdown', (ev) => {
      Sound.init();
      if (ev.pointerType === 'mouse') {
        Game.setPointer(logicalX(ev));
        Game.launch();
        return;
      }
      touchId = ev.pointerId;
      lastX = downX = ev.clientX;
      downT = performance.now();
      try { gameCanvas.setPointerCapture(ev.pointerId); } catch (e) { /* ignore */ }
      ev.preventDefault();
    });
    gameCanvas.addEventListener('pointermove', (ev) => {
      if (ev.pointerType === 'mouse') { Game.setPointer(logicalX(ev)); return; }
      if (ev.pointerId !== touchId) return;
      const r = gameCanvas.getBoundingClientRect();
      Game.nudge(((ev.clientX - lastX) / r.width) * W * 1.35);
      lastX = ev.clientX;
      ev.preventDefault();
    });
    const end = (ev) => {
      if (ev.pointerId !== touchId) return;
      touchId = null;
      if (Math.abs(ev.clientX - downX) < 12 && performance.now() - downT < 350) Game.launch();
    };
    gameCanvas.addEventListener('pointerup', end);
    gameCanvas.addEventListener('pointercancel', end);
    gameCanvas.addEventListener('contextmenu', (e) => e.preventDefault());
  }

  function togglePause() {
    if (!Game.running) return;
    if (Game.paused) { hideOverlay(); Game.resume(); }
    else { Game.pause(); showPause(); }
  }

  function hideOverlay() {
    overlay.hidden = true;
    overlay.replaceChildren();
    if (gameCanvas) gameCanvas.focus && gameCanvas.focus();
  }

  function openOverlay(cls, ...kids) {
    const label = { pause: 'Paused', clear: 'Level clear', over: 'Game over' }[cls];
    overlay.className = 'overlay ' + cls;
    overlay.replaceChildren(h('div', { class: 'panel', role: 'dialog', 'aria-modal': 'true', 'aria-label': label }, ...kids));
    overlay.hidden = false;
    const f = overlay.querySelector('[data-autofocus]') || overlay.querySelector('button');
    if (f) setTimeout(() => f.focus(), 30);
  }

  function showPause() {
    openOverlay('pause',
      h('h2', { class: 'arcade' }, 'PAUSED'),
      h('p', { class: 'muted' }, `${app.level.title} · ${fmt(app.run.score)} points`),
      h('div', { class: 'btn-col' },
        btn('Resume ▶', { kind: 'primary', attrs: { 'data-autofocus': true }, onclick: togglePause }),
        btn('Restart level', { onclick: () => { Game.stop(); app.run = newRun(); showGame(); } }),
        btn('Level select', { onclick: () => quitToLevels() })),
      soundToggles(true));
  }

  function quitToLevels() {
    if (app.run) recordScore(app.run, app.level.title);
    Game.stop();
    showLevels();
  }

  function onClear(res) {
    track('level-clear');
    const L = res.level;
    const run = app.run;
    const bonus = res.clearBonus + res.perfectBonus + res.comboBonus;
    run.score += bonus;
    const P = app.progress;
    const prev = P.cleared[L.id];
    const firstClear = !prev;
    P.cleared[L.id] = { stars: Math.max(res.stars, prev ? prev.stars : 0), score: Math.max(res.levelScore + bonus, prev ? prev.score : 0) };
    const newHi = run.score > (P.hi || 0);
    if (newHi) P.hi = run.score;
    saveProgress(app.model, P);
    recordScore(run, L.title);

    const Y = app.model.years.find((yy) => yy.year === L.year);
    const yearDone = L.kind === 'boss' || (!Y.boss && Y.playable.every((q) => P.cleared[q.id]));
    let next = nextLevelAfter(app.model, L);
    if (next && !isUnlocked(app.model, next, P)) next = app.model.levels.find((x) => isUnlocked(app.model, x, P) && !P.cleared[x.id]) || null;
    const bossJustUnlocked = firstClear && L.kind === 'quarter' && Y.boss && isUnlocked(app.model, Y.boss, P) && !P.cleared[Y.boss.id];
    if (bossJustUnlocked) next = Y.boss;

    const stars = h('div', { class: 'stars-big', 'aria-label': `${res.stars} of 3 stars` }, [0, 1, 2].map(() => h('span', null, '★')));
    const rows = [
      ['Bricks', res.levelScore],
      ['Clear bonus', res.clearBonus],
      ['No balls lost', res.perfectBonus],
      [`Best combo ×${res.maxCombo}`, res.comboBonus],
    ];
    const valEls = [];
    const tally = h('dl', { class: 'tally' }, rows.map(([k]) => {
      const dd = h('dd', null, '0');
      valEls.push(dd);
      return h('div', null, h('dt', null, k), dd);
    }));
    const totalEl = h('dd', null, fmt(run.score - bonus - res.levelScore));
    const total = h('dl', { class: 'tally total' }, h('div', null, h('dt', null, 'SCORE'), totalEl));

    const buttons = h('div', { class: 'btn-col' },
      next ? btn(next.kind === 'boss' ? `Boss: ${next.title} ▶` : `Next: ${next.title} ▶`, { kind: 'primary', attrs: { 'data-autofocus': true }, onclick: () => { run.runIndex++; app.year = app.model.years.find((yy) => yy.year === next.year); play(next, true); } }) : null,
      btn('Replay level', { onclick: () => play(L, false) }),
      btn('Level select', { onclick: () => { Game.stop(); app.year = Y; app.level = null; showLevels(); } }));

    openOverlay('clear',
      h('p', { class: 'kicker' }, yearDone ? `${L.year} complete` : L.title),
      h('h2', { class: 'arcade' }, yearDone ? `YOU BEAT ${L.year}!` : 'LEVEL CLEAR'),
      stars, tally, total,
      newHi ? h('p', { class: 'gold hi' }, '★ New high score') : null,
      bossJustUnlocked ? h('p', { class: 'unlock' }, `Unlocked: ${Y.boss.title}`) : null,
      buttons);

    // tally animation
    let skip = false;
    overlay.addEventListener('pointerdown', () => { skip = true; }, { once: true });
    (async () => {
      const starEls = $$('span', stars);
      for (let i = 0; i < 3; i++) {
        await sleep(skip ? 0 : 260);
        if (i < res.stars) { starEls[i].classList.add('on'); Sound.star(i); }
      }
      if (res.stars === 3 && !REDUCED_MOTION) confetti(overlay);
      let running = run.score - bonus - res.levelScore;
      const rowEls = $$('div', tally);
      for (let i = 0; i < rows.length; i++) {
        const v = rows[i][1];
        rowEls[i].classList.add('in');
        const steps = skip || v === 0 ? 1 : 18;
        for (let s = 1; s <= steps; s++) {
          valEls[i].textContent = (v > 0 && i > 0 ? '+' : '') + fmt((v * s) / steps);
          totalEl.textContent = fmt(running + (v * s) / steps);
          if (steps > 1) { Sound.count(); await sleep(22); }
        }
        running += v;
      }
      totalEl.textContent = fmt(run.score);
    })();
  }

  function confetti(host) {
    const wrap = h('div', { class: 'confetti', 'aria-hidden': 'true' });
    const cols = [theme.accent, GOLD, ROSE, POWERUPS.multi.color, POWERUPS.wide.color];
    for (let i = 0; i < 70; i++) {
      const piece = h('i');
      piece.style.left = Math.random() * 100 + '%';
      piece.style.background = cols[i % cols.length];
      piece.style.animationDelay = (Math.random() * 0.5).toFixed(2) + 's';
      piece.style.animationDuration = (1.6 + Math.random() * 1.4).toFixed(2) + 's';
      piece.style.setProperty('--dx', (Math.random() * 160 - 80).toFixed(0) + 'px');
      piece.style.setProperty('--rot', (Math.random() * 900 - 450).toFixed(0) + 'deg');
      wrap.append(piece);
    }
    host.append(wrap);
    setTimeout(() => wrap.remove(), 3600);
  }

  function onOver(res) {
    track('game-over');
    const run = app.run;
    const P = app.progress;
    const newHi = run.score > (P.hi || 0);
    if (newHi) { P.hi = run.score; saveProgress(app.model, P); }
    recordScore(run, res.level.title);
    openOverlay('over',
      h('h2', { class: 'arcade' }, 'GAME OVER'),
      h('p', { class: 'muted' }, `${res.level.title} · ${res.bricks} of ${res.total} bricks`),
      h('dl', { class: 'tally total' }, h('div', null, h('dt', null, 'SCORE'), h('dd', null, fmt(run.score)))),
      newHi ? h('p', { class: 'gold hi' }, '★ New high score') : h('p', { class: 'muted' }, `Best: ${fmt(P.hi || 0)}`),
      h('p', { class: 'muted small' }, 'git commit -m "try again"'),
      h('div', { class: 'btn-col' },
        btn('Try again ▶', { kind: 'primary', attrs: { 'data-autofocus': true }, onclick: () => play(res.level, false) }),
        btn('Level select', { onclick: () => { Game.stop(); showLevels(); } })));
  }

  /* ---------------- global keys ---------------- */
  function onKey(ev, down) {
    const tag = (ev.target && ev.target.tagName) || '';
    if (tag === 'INPUT' || tag === 'TEXTAREA') return;
    if (down && (ev.ctrlKey || ev.metaKey || ev.altKey)) return; // browser shortcuts such as Cmd+D
    const k = ev.key;
    if (down && (k === 'm' || k === 'M')) {
      const on = !(settings.sound || settings.music);
      Sound.setSound(on); Sound.setMusic(on);
      if (on) Sound.startMusic(app.screen === 'game' ? 'game' : 'title');
      $$('.toggle').forEach((b) => { if (/Sound|Music/.test(b.textContent)) b.setAttribute('aria-pressed', String(on)); });
      toast(on ? 'Sound on' : 'Muted');
      return;
    }
    if (app.screen !== 'game') return;
    const overlayOpen = overlay && !overlay.hidden;
    if (k === 'ArrowLeft' || k === 'a' || k === 'A') { Game.setKey(-1, down); if (!overlayOpen) ev.preventDefault(); }
    else if (k === 'ArrowRight' || k === 'd' || k === 'D') { Game.setKey(1, down); if (!overlayOpen) ev.preventDefault(); }
    else if (down && (k === ' ' || k === 'Spacebar')) {
      if (overlayOpen) return; // let focused buttons handle Space
      ev.preventDefault();
      Game.launch();
    } else if (down && (k === 'p' || k === 'P' || k === 'Escape')) {
      if (overlayOpen && !Game.paused) return;
      ev.preventDefault();
      togglePause();
    }
  }

  /* ---------------- boot ---------------- */
  async function boot() {
    root = $('#app');
    applyTheme();
    try {
      if (document.fonts && document.fonts.load) {
        await Promise.race([
          Promise.all([document.fonts.load(`16px ${FONT}`), document.fonts.load(`16px ${FONT_DOTS}`)]),
          sleep(1500),
        ]);
      }
    } catch (e) { /* fonts are a nicety */ }
    track('/contribrick/', false);
    Background.init($('#bg'));
    const unlockAudio = () => {
      Sound.init();
      if (settings.music) Sound.startMusic(app.screen === 'game' ? 'game' : 'title');
    };
    window.addEventListener('pointerdown', unlockAudio, { once: true, capture: true });
    window.addEventListener('keydown', unlockAudio, { once: true, capture: true });
    window.addEventListener('keydown', (e) => onKey(e, true));
    window.addEventListener('keyup', (e) => onKey(e, false));
    // a key released while another window has focus never sends keyup, so let go of both here
    window.addEventListener('blur', () => { Game.setKey(-1, false); Game.setKey(1, false); });
    window.addEventListener('blur', () => { if (app.screen === 'game' && Game.running && !Game.paused && !Game.ai) togglePause(); });
    document.addEventListener('visibilitychange', () => { if (document.hidden && app.screen === 'game' && Game.running && !Game.paused && !Game.ai) togglePause(); });

    const params = new URLSearchParams(location.search);
    const u = params.get('user') || params.get('u');
    if (u && USERNAME_RE.test(u)) startLoad(u, params.has('demo'));
    else showTitle();
  }

  return {
    boot, toast,
    get app() { return app; },
    startLoad, showTitle, showLevels,
    async startDemo(login) {
      const model = buildModel(demoGraph(login || DEMO_LOGIN));
      app.model = model;
      app.progress = loadProgress(model);
      app.year = model.years[0];
      const L = model.levels[0];
      app.run = newRun();
      app.level = L;
      showGame();
      return L;
    },
  };
})();

/* ---------- debug hooks ---------- */
window.Contribrick = {
  startDemo: (login) => UI.startDemo(login),
  forceClear: () => Game.forceClear(),
  spawnPowerup: (type) => Game.spawnPowerup(type || 'multi'),
  givePowerup: (type) => Game.givePowerup(type || 'multi'),
  loseBall: () => Game.loseBall(),
  ai: (on) => Game.setAI(on === undefined ? true : on),
  speed: (x) => Game.setSpeed(x),
  get state() { return Game.state; },
  get app() { return UI.app; },
};

if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', () => UI.boot());
else UI.boot();
