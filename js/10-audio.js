/* ==========================================================================
   Audio — synthesized arcade SFX + a small chiptune sequencer (WebAudio)
   ========================================================================== */

const Sound = (() => {
  let ac = null, master, sfxBus, musicBus, musicFilter, noiseBuf;
  let lastTick = 0;
  const midiHz = (m) => 440 * Math.pow(2, (m - 69) / 12);
  // C-major pentatonic across ~3 octaves; brick rows and combos walk up this scale
  const PENTA = [];
  for (let o = 0; o < 4; o++) for (const s of [0, 2, 4, 7, 9]) PENTA.push(48 + o * 12 + s);

  function init() {
    if (ac) {
      if (ac.state === 'suspended') ac.resume().catch(() => {});
      return;
    }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    try { ac = new AC(); } catch (e) { ac = null; return; }
    const comp = ac.createDynamicsCompressor();
    comp.threshold.value = -16; comp.knee.value = 12; comp.ratio.value = 5;
    comp.attack.value = 0.004; comp.release.value = 0.18;
    master = ac.createGain(); master.gain.value = 0.8;
    sfxBus = ac.createGain(); sfxBus.gain.value = settings.sound ? 0.55 : 0;
    musicBus = ac.createGain(); musicBus.gain.value = settings.music ? 0.2 : 0;
    musicFilter = ac.createBiquadFilter(); musicFilter.type = 'lowpass'; musicFilter.frequency.value = 2600;
    // a short slapback echo gives the bleeps some cabinet "room"
    const send = ac.createGain(); send.gain.value = 0.16;
    const delay = ac.createDelay(1); delay.delayTime.value = 0.16;
    const fb = ac.createGain(); fb.gain.value = 0.28;
    sfxBus.connect(comp);
    sfxBus.connect(send); send.connect(delay); delay.connect(fb); fb.connect(delay); delay.connect(comp);
    musicBus.connect(musicFilter); musicFilter.connect(comp);
    comp.connect(master); master.connect(ac.destination);
    noiseBuf = ac.createBuffer(1, ac.sampleRate, ac.sampleRate);
    const data = noiseBuf.getChannelData(0);
    for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
  }

  function tone(o) {
    if (!ac) return;
    const t = ac.currentTime + (o.when || 0);
    const osc = ac.createOscillator();
    const g = ac.createGain();
    osc.type = o.type || 'square';
    osc.frequency.setValueAtTime(o.freq, t);
    if (o.slide) osc.frequency.exponentialRampToValueAtTime(Math.max(20, o.freq * o.slide), t + o.dur);
    const vol = o.vol || 0.2;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(vol, t + (o.attack || 0.004));
    g.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
    osc.connect(g); g.connect(o.dest || sfxBus);
    osc.start(t); osc.stop(t + o.dur + 0.03);
  }

  function noise(o) {
    if (!ac) return;
    const t = ac.currentTime + (o.when || 0);
    const src = ac.createBufferSource(); src.buffer = noiseBuf; src.loop = true;
    const f = ac.createBiquadFilter(); f.type = o.filter || 'bandpass';
    f.frequency.setValueAtTime(o.freq || 2000, t);
    if (o.sweep) f.frequency.exponentialRampToValueAtTime(o.sweep, t + o.dur);
    f.Q.value = o.q || 1;
    const g = ac.createGain();
    g.gain.setValueAtTime(o.vol || 0.15, t);
    g.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
    src.connect(f); f.connect(g); g.connect(o.dest || sfxBus);
    src.start(t, Math.random() * 0.5); src.stop(t + o.dur + 0.03);
  }

  /* ---------------- music ---------------- */
  const PROG = [
    { bass: 45, chord: [57, 60, 64] }, // Am
    { bass: 41, chord: [57, 60, 65] }, // F
    { bass: 48, chord: [55, 60, 64] }, // C
    { bass: 43, chord: [55, 59, 62] }, // G
  ];
  const ARP = [0, 1, 2, 3, 2, 1, 2, 3];
  const music = { on: false, mode: 'title', step: 0, next: 0, timer: null, bpm: 116 };

  function musicTick() {
    if (!ac || !music.on) return;
    const s16 = 60 / music.bpm / 4;
    while (music.next < ac.currentTime + 0.14) {
      playStep(music.step, music.next, s16);
      music.next += s16;
      music.step = (music.step + 1) % 64;
    }
  }
  function playStep(step, t, s16) {
    const when = t - ac.currentTime;
    const bar = (step / 16) | 0, s = step % 16;
    const p = PROG[bar];
    const game = music.mode === 'game';
    if (s % 2 === 0) {
      const oct = s % 8 === 6 ? 12 : 0;
      tone({ freq: midiHz(p.bass + oct), type: 'triangle', dur: s16 * 1.7, vol: 0.34, when, dest: musicBus });
    }
    const notes = [p.chord[0] + 12, p.chord[1] + 12, p.chord[2] + 12, p.chord[0] + 24];
    if (game || s % 2 === 0) {
      tone({ freq: midiHz(notes[ARP[s % 8]]), type: 'square', dur: s16 * 0.85, vol: game ? 0.05 : 0.045, when, dest: musicBus });
    }
    if (!game && s === 0) {
      for (const n of p.chord) tone({ freq: midiHz(n), type: 'triangle', dur: s16 * 14, vol: 0.05, attack: 0.3, when, dest: musicBus });
    }
    if (game) {
      if (s % 8 === 0) tone({ freq: 150, slide: 0.28, type: 'sine', dur: 0.16, vol: 0.5, when, dest: musicBus });
      if (s % 8 === 4) noise({ freq: 1800, q: 0.8, dur: 0.12, vol: 0.16, when, dest: musicBus });
      if (s % 2 === 1) noise({ filter: 'highpass', freq: 7000, dur: 0.03, vol: 0.07, when, dest: musicBus });
    }
  }

  return {
    PENTA,
    init,
    get ready() { return !!ac; },
    setSound(on) {
      settings.sound = on; saveSettings();
      if (sfxBus) sfxBus.gain.setTargetAtTime(on ? 0.55 : 0, ac.currentTime, 0.02);
    },
    setMusic(on) {
      settings.music = on; saveSettings();
      if (musicBus) musicBus.gain.setTargetAtTime(on ? 0.2 : 0, ac.currentTime, 0.05);
    },
    duck(on) {
      if (musicBus && settings.music) musicBus.gain.setTargetAtTime(on ? 0.07 : 0.2, ac.currentTime, 0.08);
    },
    startMusic(mode) {
      if (!ac) return;
      music.mode = mode || 'title';
      if (music.on) return;
      music.on = true; music.step = 0; music.next = ac.currentTime + 0.08;
      clearInterval(music.timer);
      music.timer = setInterval(musicTick, 25);
    },
    setMusicMode(mode) { music.mode = mode; },
    stopMusic() { music.on = false; clearInterval(music.timer); },

    /* ---------------- sfx ---------------- */
    ui() { tone({ freq: 1320, type: 'square', dur: 0.03, vol: 0.05 }); },
    confirm() {
      tone({ freq: midiHz(72), type: 'square', dur: 0.07, vol: 0.09 });
      tone({ freq: midiHz(79), type: 'square', dur: 0.12, vol: 0.09, when: 0.06 });
    },
    paddle(rel) {
      tone({ freq: 300 + rel * 60, type: 'square', dur: 0.06, vol: 0.12 });
      tone({ freq: 150, type: 'triangle', dur: 0.1, vol: 0.22 });
    },
    wall() { tone({ freq: 660, type: 'triangle', dur: 0.035, vol: 0.06 }); },
    brickHit(row, combo) {
      const i = clamp(6 - row + ((combo / 3) | 0), 0, PENTA.length - 1);
      tone({ freq: midiHz(PENTA[i] + 12), type: 'square', dur: 0.07, vol: 0.09 });
    },
    brickBreak(row, combo, strength) {
      const i = clamp(6 - row + ((combo / 3) | 0), 0, PENTA.length - 1);
      const f = midiHz(PENTA[i] + 12);
      tone({ freq: f, type: 'square', dur: 0.1, vol: 0.1 });
      tone({ freq: f * 2, type: 'triangle', dur: 0.16, vol: 0.09, when: 0.025 });
      noise({ freq: 2400 + strength * 500, q: 0.7, dur: 0.07 + strength * 0.015, vol: 0.06 + strength * 0.012 });
    },
    burn() { noise({ freq: 900, sweep: 300, q: 0.6, dur: 0.12, vol: 0.12 }); tone({ freq: 110, type: 'sawtooth', dur: 0.08, vol: 0.05 }); },
    gold() {
      [72, 76, 79, 84, 88].forEach((m, i) => tone({ freq: midiHz(m), type: 'square', dur: 0.12, vol: 0.09, when: i * 0.05 }));
      noise({ freq: 5000, q: 0.5, dur: 0.3, vol: 0.08 });
    },
    tick(i) {
      const now = ac ? ac.currentTime : 0;
      if (now - lastTick < 0.028) return;
      lastTick = now;
      tone({ freq: midiHz(PENTA[clamp(i, 0, PENTA.length - 1)] + 12), type: 'triangle', dur: 0.05, vol: 0.05 });
    },
    launch() { tone({ freq: 400, slide: 2.2, type: 'square', dur: 0.12, vol: 0.09 }); },
    drop() { tone({ freq: midiHz(88), type: 'triangle', dur: 0.08, vol: 0.05 }); tone({ freq: midiHz(93), type: 'triangle', dur: 0.1, vol: 0.05, when: 0.05 }); },
    powerup(key) {
      const seq = { multi: [72, 79, 84, 91], fire: [60, 67, 72, 79], wide: [67, 71, 74, 79], life: [72, 76, 79, 84] }[key] || [72, 76, 79];
      seq.forEach((m, i) => tone({ freq: midiHz(m), type: 'square', dur: 0.1, vol: 0.1, when: i * 0.055 }));
      if (key === 'fire') noise({ freq: 600, sweep: 2600, q: 0.5, dur: 0.5, vol: 0.14 });
      if (key === 'life') tone({ freq: midiHz(96), type: 'triangle', dur: 0.4, vol: 0.08, when: 0.22 });
    },
    lose() {
      tone({ freq: 520, slide: 0.18, type: 'sawtooth', dur: 0.7, vol: 0.12 });
      tone({ freq: 260, slide: 0.18, type: 'square', dur: 0.7, vol: 0.08, when: 0.04 });
      noise({ freq: 400, sweep: 80, dur: 0.6, vol: 0.12, filter: 'lowpass' });
    },
    clear() {
      const seq = [72, 76, 79, 84, 79, 84, 88, 91];
      seq.forEach((m, i) => tone({ freq: midiHz(m), type: 'square', dur: 0.14, vol: 0.1, when: i * 0.085 }));
      [60, 64, 67, 72].forEach((m) => tone({ freq: midiHz(m), type: 'triangle', dur: 1.2, vol: 0.08, when: 0.7, attack: 0.02 }));
    },
    over() {
      [67, 63, 60, 55].forEach((m, i) => tone({ freq: midiHz(m), type: 'square', dur: 0.3, vol: 0.1, when: i * 0.22 }));
      tone({ freq: midiHz(43), type: 'triangle', dur: 1.2, vol: 0.2, when: 0.88 });
    },
    star(i) { tone({ freq: midiHz(84 + i * 4), type: 'square', dur: 0.12, vol: 0.09 }); tone({ freq: midiHz(96 + i * 4), type: 'triangle', dur: 0.2, vol: 0.06, when: 0.04 }); },
    count() { tone({ freq: 1760, type: 'square', dur: 0.015, vol: 0.03 }); },
  };
})();
