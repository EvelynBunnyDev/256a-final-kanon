/* 花音 kanon: the page toy.
   the same acoustics as the chuck program, in ~400 lines of webaudio:
   - one big flower: each petal is a partial of G3. touch a petal, hear it.
   - a small meadow; click a flower to put it in the vase. flowers in the vase
     really sound together, so you hear them beat. petals flicker at the true
     beat rate |f1 - f2|; partials that coincide get a thread.
   - the newest flower listens and glides into the just ratio that beats least.
   - two hidden things: stillness, and one morning glory.
   - the colophon at the bottom is night; every partial you put in the vase
     comes back as a firefly.
   no framework, no build step. audio only after a click. */
(() => {
  "use strict";
  // svg namespace, the stage svg (viewBox 1000 x 620, so every coordinate
  // below is in those units, not screen px). no stage, no toy.
  const NS = "http://www.w3.org/2000/svg";
  const svg = document.getElementById("stage");
  if (!svg) return;
  // #demo drives itself on a timer (headless browsers don't always tick rAF)
  // normally this is requestAnimationFrame. #demo may run in a
  // headless browser, which may never paint, so rAF can stall forever.
  // a 16 ms setTimeout (about 60 fps) keeps the loop running anyway and
  // hands it the same kind of timestamp (ms since page load).
  const raf = location.hash === "#demo" ? (cb) => setTimeout(() => cb(performance.now()), 16) : (cb) => requestAnimationFrame(cb);
  // prefers-reduced-motion is read once. when set: no sway, no petal flicker,
  // no firefly drift or blink. the beat rate is said in words instead.
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const $ = (id) => document.getElementById(id);
  // make an svg element, set its attributes, append it (to the stage by default).
  // returns the element so it can be kept and animated.
  const el = (tag, attrs = {}, parent = svg) => {
    const n = document.createElementNS(NS, tag);
    for (const k in attrs) n.setAttribute(k, attrs[k]);
    parent.appendChild(n);
    return n;
  };

  // ---------- tone <-> picture (same rules as util.ck) ----------
  // midi note number to Hz (A4 = 69 = 440 Hz), and back.
  const hz = (m) => 440 * Math.pow(2, (m - 69) / 12);
  const midiOf = (f) => 69 + 12 * Math.log2(f / 440);
  // the interval from b up to a, in cents (100 per equal-tempered semitone).
  const cents = (a, b) => 1200 * Math.log2(a / b);
  const NAMES = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"];
  // midi to a note name like "G3" (midi 60 is C4).
  const nameOf = (m) => { const r = Math.round(m); return NAMES[((r % 12) + 12) % 12] + (Math.floor(r / 12) - 1); };
  // pitch class to hue, 0..1. multiplying by 7 mod 12 walks the circle of
  // fifths, so neighbours in hue are a fifth apart and sound related.
  // 0.96 just rotates the wheel so the palette lands where it looks right.
  function hueOf(m) {
    const pc = ((Math.round(m) % 12) + 12) % 12;
    return (0.96 + ((pc * 7) % 12) / 12) % 1;   // circle of fifths
  }
  // a petal's fill for midi m. light raises brightness (0..1 when a petal sings);
  // a negative light darkens it (threads use -0.4). css has no hsv, so the
  // hsv is converted to hsl here. lightness is capped at 95% so it never goes white.
  function petalColor(m, light = 0) {
    // hsv(h, .5, .86) as hsl
    const h = hueOf(m) * 360, s = 0.5, v = 0.86 + light * 0.1;
    const l = v * (1 - s / 2), sl = l === 0 || l === 1 ? 0 : (v - l) / Math.min(l, 1 - l);
    return `hsl(${h.toFixed(1)} ${(sl * 100).toFixed(1)}% ${(Math.min(l, .95) * 100).toFixed(1)}%)`;
  }
  // Sethares' fit of Plomp & Levelt
  // roughness of two sine partials: f1, f2 in Hz, a1, a2 linear amplitudes.
  // s scales the gap to the critical band at the lower frequency, so the same
  // gap in Hz is rougher low down than high up. the difference of two
  // exponentials is zero at unison, peaks at about a quarter of a critical band,
  // and falls away as the partials separate. result is unitless; only sums and
  // comparisons of it matter. here it only drives how much the vase sways.
  function rough(f1, a1, f2, a2) {
    const s = 0.24 / (0.0207 * Math.min(f1, f2) + 18.96), d = Math.abs(f2 - f1);
    return a1 * a2 * (Math.exp(-3.51 * s * d) - Math.exp(-5.75 * s * d));
  }
  // the just ratios a flower may settle into (p:q, unison up to the major
  // seventh). octaves are added in negotiate().
  const RATIOS = [[1, 1], [16, 15], [9, 8], [6, 5], [5, 4], [4, 3], [3, 2], [8, 5], [5, 3], [9, 5], [15, 8]];

  // ---------- audio ----------
  // one AudioContext, made lazily: browsers only allow sound after a gesture.
  // gain staging: each partial's gain is its normalized amplitude (a flower sums
  // to 1), each flower's drone bus is 0.16, and everything goes through master
  // (0.14 when on). five flowers at once stay well under clipping, and the
  // compressor at -16 dB catches the plucks that land on top of the drones.
  let ctx = null, master = null, soundOn = false;
  const btn = $("sound");
  // build the graph once: master gain (starts at 0) -> compressor -> speakers.
  // does nothing if webaudio is missing; the toy still works silently.
  function ensureAudio() {
    if (ctx) return;
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    ctx = new AC();
    master = ctx.createGain(); master.gain.value = 0;
    const comp = ctx.createDynamicsCompressor(); comp.threshold.value = -16;
    master.connect(comp).connect(ctx.destination);
  }
  // turn sound on or off. resume() is needed because a context made outside a
  // gesture starts suspended. the master fades with an 80 ms time constant so
  // switching never clicks. also keeps the button's label and aria in sync.
  function setSound(on) {
    ensureAudio();
    if (!ctx) return;
    soundOn = on;
    if (ctx.state === "suspended") ctx.resume();
    master.gain.setTargetAtTime(on ? 0.14 : 0, ctx.currentTime, 0.08);
    btn.setAttribute("aria-pressed", String(on));
    btn.textContent = on ? "sound: on" : "sound: off";
  }
  btn.addEventListener("click", (e) => { e.stopPropagation(); setSound(!soundOn); });
  // the first touch anywhere on the toy turns sound on (a user gesture)
  $("play").addEventListener("pointerdown", () => { if (!ctx) setSound(true); }, { once: true });

  // a single plucked sine. f in Hz, amp linear gain, dur in seconds (roughly
  // how long it rings), when in seconds from now. a 20 ms rise, then an
  // exponential fall with time constant dur / 4. the oscillator is stopped a
  // little after dur so nodes don't pile up. silent if sound is off.
  function blip(f, amp, dur, when = 0) {
    if (!ctx || !soundOn) return;
    const t = ctx.currentTime + when, o = ctx.createOscillator(), g = ctx.createGain();
    o.frequency.value = f; g.gain.value = 0;
    g.gain.linearRampToValueAtTime(amp, t + 0.02);
    g.gain.setTargetAtTime(0, t + 0.04, dur / 4);
    o.connect(g).connect(master); o.start(t); o.stop(t + dur + 0.2);
  }

  // ---------- species (same as acoustics.ck) ----------
  // a spectrum: n partials with multiples 1, 2, 3... (or 1, 3, 5... if odd),
  // amplitude 1 / h^r so bigger r is a darker, purer tone. amplitudes are
  // normalized to sum to 1, so every species is equally loud as a whole.
  function harmonic(n, r, odd = false) {
    const mult = [], amp = [];
    for (let k = 0; k < n; k++) { const h = odd ? 2 * k + 1 : k + 1; mult.push(h); amp.push(1 / Math.pow(h, r)); }
    const s = amp.reduce((a, b) => a + b, 0);
    return { mult, amp: amp.map((a) => a / s) };
  }
  // the five flowers. w is petal width (fraction of length). yamabuki is
  // odd harmonics only, a hollow clarinet-like tone. azami is the wild one:
  // its upper partials are detuned by up to wild = 14 cents, so it can never
  // be perfectly still.
  const SPECIES = {
    kikyo: { ...harmonic(5, 1.0), w: 0.42, name: "kikyō" },
    nadeshiko: { ...harmonic(7, 0.75), w: 0.26, name: "nadeshiko" },
    yamabuki: { ...harmonic(5, 0.9, true), w: 0.5, name: "yamabuki" },
    asagao: { ...harmonic(6, 1.4), w: 0.62, name: "asagao" },
    azami: { ...harmonic(8, 0.8), w: 0.14, name: "azami", wild: 14 },
  };
  // svg path for one petal: two cubic curves, len long, w * len wide.
  function petalPath(len, w) {
    // a petal from the heart outward along +x
    const h = len * w / 2;
    return `M0 0 C ${len * .25} ${-h * 1.3}, ${len * .8} ${-h * 1.1}, ${len} 0 C ${len * .8} ${h * 1.1}, ${len * .25} ${h * 1.3}, 0 0 Z`;
  }

  // ---------- the scene ----------
  // static scenery, drawn once. GROUND is the soil line in svg units. the
  // alcove and plank on the right are where the vase stands. the grass is 90
  // blades whose spacing and height come from sines, so it looks loose but is
  // the same on every load.
  const GROUND = 545;
  el("rect", { class: "alcove", x: 690, y: 110, width: 280, height: 450 });
  el("rect", { class: "plank", x: 690, y: 556, width: 280, height: 6 });
  const ground = el("g", { class: "ground" });
  for (let i = 0; i < 90; i++) {
    const x = 20 + i * 7.3 + Math.sin(i * 7.7) * 3, h = 10 + 16 * (0.5 + 0.5 * Math.sin(i * 3.1));
    el("line", { x1: x, y1: GROUND + 6, x2: x + Math.sin(i) * 3, y2: GROUND - h }, ground);
  }

  // --- the big flower: G3, six petals = six partials ---
  // f0 in Hz (G3 = midi 55), n petals, x / y of the heart in svg units.
  const BIG = { f0: 196, n: 6, x: 360, y: 250 };
  el("path", { class: "stem", d: `M${BIG.x} ${GROUND} C ${BIG.x - 4} ${GROUND - 120}, ${BIG.x + 6} ${BIG.y + 120}, ${BIG.x} ${BIG.y}` });
  el("path", { class: "leaf", d: `M${BIG.x} ${GROUND - 110} c 20 -30 50 -34 62 -30 c -14 18 -40 34 -62 30 z` });
  const bigG = el("g", { transform: `translate(${BIG.x} ${BIG.y})` });
  const bigPetals = [];
  // petal k is partial k + 1 with amplitude 1 / (k + 1) (a sawtooth's
  // spectrum). length goes with sqrt(amp), so petal area roughly tracks
  // loudness. hovering or touching a petal plays just that partial.
  // lit (0..1) is the glow, and it decays in frame().
  for (let k = 0; k < BIG.n; k++) {
    const amp = 1 / (k + 1), len = 46 + 104 * Math.sqrt(amp), a = (360 * k) / BIG.n - 90 + 20;
    const g = el("g", { transform: `rotate(${a})` }, bigG);
    const p = el("path", { class: "petal", d: petalPath(len, 0.42), fill: petalColor(55), "fill-opacity": 0.82 }, g);
    p.setAttribute("role", "button");
    p.setAttribute("aria-label", `petal ${k + 1}: partial ${k + 1}, ${Math.round((k + 1) * BIG.f0)} hertz`);
    const lab = el("text", { class: "petal-k", x: len + 8, y: 4, opacity: 0 }, g);
    lab.textContent = `${k + 1} /// ${Math.round((k + 1) * BIG.f0)} Hz`;
    const state = { p, lab, k, lit: 0 };
    bigPetals.push(state);
    const sing = () => { state.lit = 1; blip((k + 1) * BIG.f0, 0.5 * amp + 0.08, 1.4); found("petal"); };
    p.addEventListener("pointerenter", sing);
    p.addEventListener("pointerdown", sing);
  }
  // the heart plays all six partials together, staggered by 12 ms each. heard
  // together they fuse into one note: the point of the whole piece.
  const heart = el("circle", { class: "heart", r: 9 }, bigG);
  heart.setAttribute("role", "button"); heart.setAttribute("aria-label", "the heart: all six partials at once (one note)");
  heart.addEventListener("pointerdown", () => {
    bigPetals.forEach((s, k) => { s.lit = 1; blip((k + 1) * BIG.f0, 0.45 / (k + 1), 2.4, k * 0.012); });
    whisper("six petals, one note. a flower is a chord of a single tone.");
  });

  // --- the meadow: five small flowers (equal-tempered, like the program's) ---
  const MEADOW = [
    { m: 55, sp: "kikyo", x: 70 }, { m: 62, sp: "nadeshiko", x: 140 }, { m: 59, sp: "asagao", x: 215 },
    { m: 64, sp: "yamabuki", x: 520 }, { m: 65, sp: "azami", x: 600 },
  ];
  // height is pitch. in the meadow 11 svg units per semitone, in the vase 13
  // (steeper, so small glides in cents are visible). VX is the vase's centre
  // and MOUTH the y of its mouth, where vase stems start.
  const meadowY = (m) => 520 - (m - 50) * 11;
  const vaseY = (m) => 440 - (m - 50) * 13;
  const VX = 830, MOUTH = 452;
  // the vase is two flat shapes: body and one streak of glaze.
  // threadsG holds the threads, rebuilt every frame.
  const vaseG = el("g");
  el("path", { class: "vase-body", d: `M${VX - 12} ${MOUTH} L${VX + 12} ${MOUTH} L${VX + 16} ${MOUTH + 9} L${VX + 32} ${MOUTH + 40} L${VX + 38} ${MOUTH + 74} L${VX + 33} ${MOUTH + 98} L${VX + 22} ${MOUTH + 104} L${VX - 22} ${MOUTH + 104} L${VX - 33} ${MOUTH + 98} L${VX - 38} ${MOUTH + 74} L${VX - 32} ${MOUTH + 40} L${VX - 16} ${MOUTH + 9} Z` });
  el("path", { class: "vase-glaze", d: `M${VX + 22} ${MOUTH + 44} l5 1 l4 30 l-4 20 l-3 -1 l3 -19 z` });
  const threadsG = el("g");

  // one record per meadow flower. f0 is the current fundamental in Hz and
  // target is where it is gliding to. arrived is its order into the vase,
  // t is seconds since it arrived, lean is its stem's x offset in the vase.
  // detune is a per-partial multiplier: 1 for normal species. for azami it is
  // a fixed pseudo-random offset of up to +-14 cents from the integer
  // arithmetic, so it is wild but the same each load. the fundamental stays true.
  // hx / hy is the head's drawn position, eased toward where it belongs.
  const flowers = MEADOW.map((d, i) => {
    const sp = SPECIES[d.sp];
    const f = { i, ...d, spec: sp, f0: hz(d.m), target: hz(d.m), inVase: false, arrived: 0, t: 0, lean: 0,
      detune: sp.mult.map((_, k) => (sp.wild && k > 0 ? Math.pow(2, (((i * 37 + k * 53) % 29) / 29 * 2 - 1) * sp.wild / 1200) : 1)),
      voice: null, petals: [], hx: d.x, hy: meadowY(d.m) };
    f.g = el("g", { class: "meadow-flower" });
    f.g.setAttribute("role", "button");
    f.stem = el("path", { class: "stem", "stroke-width": 1.5 }, f.g);
    f.head = el("g", { class: "m-head" }, f.g);
    sp.mult.forEach((_, k) => {
      const len = 7 + 22 * Math.sqrt(sp.amp[k] / sp.amp[0]);
      const g = el("g", { transform: `rotate(${(360 * k) / sp.mult.length + 20})` }, f.head);
      f.petals.push(el("path", { class: "petal", d: petalPath(len, sp.w), fill: petalColor(d.m), "fill-opacity": 0.84 }, g));
    });
    el("circle", { r: 3.2, fill: "#26231f" }, f.head);
    f.label = el("text", { class: "m-label" }, f.g);
    // click toggles meadow and vase. hovering a meadow flower previews its note.
    f.g.addEventListener("click", () => (f.inVase ? toMeadow(f) : toVase(f)));
    f.g.addEventListener("pointerenter", () => { if (!f.inVase) blip(f.f0, 0.12, 0.9); });
    return f;
  });

  // a flower's current partial frequencies in Hz.
  function partials(f) { return f.spec.mult.map((m, k) => f.f0 * m * f.detune[k]); }
  // how much flower f would beat if its fundamental were f0c (Hz), against every
  // other flower in the vase. other flowers are taken at their target, not where
  // they are now (gs scales their current partials to it), so a glide in progress
  // doesn't fool the choice. a pair counts if it is 0.15 to 20 Hz apart: closer
  // than 0.15 Hz is one swell every 7 s or more, which reads as agreement (a
  // thread); past 20 Hz the ear hears roughness or two tones, not a beat. each
  // pair is weighted by the product of the two amplitudes, so faint upper
  // partials matter little.
  function beatIf(f, f0c) {
    let b = 0;
    for (const g of flowers) {
      if (!g.inVase || g === f) continue;
      const gs = g.target / g.f0;
      f.spec.mult.forEach((m, k) => {
        const fa = f0c * m * f.detune[k];
        partials(g).forEach((fb, l) => { const df = Math.abs(fa - fb * gs); if (df > 0.15 && df < 20) b += f.spec.amp[k] * g.spec.amp[l]; });
      });
    }
    return b;
  }
  // the newest flower listens. candidates: every just ratio, in any of seven
  // octaves, above or below each flower that came before it (later ones are
  // skipped, so older flowers never get pushed around). only candidates within
  // 35 cents of where it already is count, so it adjusts, not jumps. score is
  // the beating it would cause plus 0.0004 per cent moved: a tiny tie breaker
  // (35 cents costs 0.014) so among equally calm choices it takes the nearest.
  // the drone's oscillators glide with a 0.9 s time constant, the same one the
  // picture uses in frame().
  function negotiate(f) {
    let best = null, bestScore = 1e9;
    for (const g of flowers) {
      if (!g.inVase || g === f || g.arrived > f.arrived) continue;
      for (let o = -3; o <= 3; o++) for (const [p, q] of RATIOS) {
        const c = g.target * (p / q) * Math.pow(2, o), d = Math.abs(cents(f.f0, c));
        if (d > 35) continue;
        const score = beatIf(f, c) + 0.0004 * d;
        if (score < bestScore) { bestScore = score; best = { c, name: `${p}:${q}` }; }
      }
    }
    if (!best) return;
    f.target = best.c;
    f.ratio = best.name;
    if (f.voice) f.voice.osc.forEach((o, k) => o.frequency.setTargetAtTime(best.c * f.spec.mult[k] * f.detune[k], ctx.currentTime, 0.9));
  }

  // arrivals counts every entry into the vase. peak is the most flowers the vase
  // has held since it was last empty; the morning glory needs it.
  let arrivals = 0, peak = 0;
  function vaseCount() { return flowers.filter((f) => f.inVase).length; }
  // put a flower in the vase: pick a stem lean (px) from a fixed fan so the
  // bouquet spreads, pluck its partials once, then start a drone: one sine per
  // partial at its amplitude, into a bus that fades in to 0.16 and is panned by
  // its lean (lean / 70, so within about -0.55..0.75). the two drones really add
  // in the air, which is why you hear beating: nothing fakes it. every partial
  // is also kept for the fireflies. without sound (no context yet) the flower
  // still moves and shows its relations.
  function toVase(f) {
    if (vaseCount() >= 5) return;
    f.inVase = true; f.arrived = ++arrivals; f.t = 0; f.ratio = null;
    f.lean = [-38, 34, -14, 52, 12][(arrivals - 1) % 5];
    peak = Math.max(peak, vaseCount());
    f.g.classList.replace("meadow-flower", "vase-flower");
    f.g.setAttribute("aria-label", `${f.spec.name} ${nameOf(f.m)} in the vase. click to put it back`);
    // a pluck, then the drone
    partials(f).forEach((p, k) => blip(p, 0.35 * f.spec.amp[k], 0.5));
    if (ctx) {
      const out = ctx.createGain(); out.gain.value = 0;
      const pan = ctx.createStereoPanner ? ctx.createStereoPanner() : null;
      if (pan) { pan.pan.value = f.lean / 70; out.connect(pan).connect(master); } else out.connect(master);
      const osc = partials(f).map((p, k) => {
        const o = ctx.createOscillator(), g = ctx.createGain();
        o.frequency.value = p; g.gain.value = f.spec.amp[k];
        o.connect(g).connect(out); o.start();
        return o;
      });
      out.gain.setTargetAtTime(0.16, ctx.currentTime + 0.1, 0.4);
      f.voice = { out, osc };
    }
    fireflies.push(...partials(f).map((p) => ({ f: p, m: f.m })));
    whisperFor();
  }
  // back to the meadow, back to equal temperament. the drone fades with a 0.25 s
  // time constant; after 1.5 s (six time constants, inaudible) the oscillators
  // stop. an empty vase forgets its peak.
  function toMeadow(f) {
    f.inVase = false; f.f0 = hz(f.m); f.target = f.f0;
    f.g.classList.replace("vase-flower", "meadow-flower");
    if (f.voice) {
      const v = f.voice; v.out.gain.setTargetAtTime(0, ctx.currentTime, 0.25);
      setTimeout(() => v.osc.forEach((o) => o.stop()), 1500);
      f.voice = null;
    }
    if (vaseCount() === 0) peak = 0;
    whisperFor();
  }

  // ---------- words ----------
  let lastWhisper = "";
  // the one line of guidance under the toy. it fades out, swaps text at 300 ms
  // (halfway through the css .6 s fade), and fades back. repeats are ignored,
  // which matters because reduced motion calls this every frame.
  function whisper(s) {
    if (s === lastWhisper) return;
    lastWhisper = s;
    const w = $("whisper");
    w.style.opacity = 0;
    setTimeout(() => { w.textContent = s; w.style.opacity = 1; }, 300);
  }
  // what to say depends only on how many flowers are in the vase.
  function whisperFor() {
    const n = vaseCount();
    if (n === 0) whisper("touch a petal. each one is a partial of G3. then pick a flower from the meadow.");
    else if (n === 1) whisper("bring it company.");
    else if (n === 2) whisper("watch the petals: a flicker is two partials a few Hz apart. a thread is two that agree.");
    else whisper("the newest flower listens, and settles into the ratio that beats least.");
  }
  // the two hidden things. "petal" is passed by petals but isn't a secret, so it
  // is ignored. finding one updates the counter and unhides its section further
  // down the page (gift-still or gift-glory), with the fade from .revealed.
  const secrets = new Set();
  function found(what) {
    if (what === "petal" || secrets.has(what)) return;
    secrets.add(what);
    $("found").innerHTML = `hidden here: <b>${secrets.size}</b>/2`;
    const sec = $(what === "still" ? "gift-still" : "gift-glory");
    if (sec) { sec.hidden = false; sec.classList.add("revealed"); }
  }

  // ---------- the frame loop ----------
  // one loop draws everything. stillFor is seconds of continuous stillness.
  let last = performance.now(), stillFor = 0, glory = false, poemOn = false;
  const poemEl = $("poem");
  // now is ms. dt is seconds since the last frame, capped at 50 ms so a tab
  // that was hidden doesn't make everything jump.
  function frame(now) {
    const dt = Math.min(0.05, (now - last) / 1000); last = now;
    const t = now / 1000;
    // the big flower's petals fade back after they sing
    bigPetals.forEach((s) => {
      s.lit = Math.max(0, s.lit - dt * 0.8);
      s.p.setAttribute("fill", petalColor(55, s.lit));
      s.p.setAttribute("fill-opacity", (0.78 + 0.2 * s.lit).toFixed(3));
      s.lab.setAttribute("opacity", (s.lit * 0.9).toFixed(3));
    });
    // glides (same time constant as the audio's setTargetAtTime)
    // 1.4 s after arriving, a flower negotiates once (the frame that crosses 1.4).
    // then f0 eases toward target exponentially with tau 0.9 s, which is what
    // setTargetAtTime does to the oscillators, so picture and sound stay together.
    const inV = flowers.filter((f) => f.inVase);
    inV.forEach((f) => {
      f.t += dt;
      if (f.t > 1.4 && f.t - dt <= 1.4) negotiate(f);
      f.f0 += (f.target - f.f0) * (1 - Math.exp(-dt / 0.9));
    });
    // relations: beating petals and threads
    // every partial of every vase flower against every partial of every other.
    // beat holds, per flower and per petal, the strongest beat it is in: its rate
    // in Hz and how strongly to show it (0..1). B sums beat weight, R sums roughness.
    // threads are thrown away and redrawn each frame; there are only a few.
    const beat = new Map(); let B = 0, R = 0;
    while (threadsG.firstChild) threadsG.firstChild.remove();
    inV.forEach((f) => beat.set(f, f.spec.mult.map(() => ({ hz: 0, amt: 0 }))));
    for (let a = 0; a < inV.length; a++) for (let b = a + 1; b < inV.length; b++) {
      const A = inV[a], Bf = inV[b], pa = partials(A), pb = partials(Bf);
      pa.forEach((fa, k) => pb.forEach((fb, l) => {
        const df = Math.abs(fa - fb), w = A.spec.amp[k] * Bf.spec.amp[l];
        R += rough(fa, A.spec.amp[k], fb, Bf.spec.amp[l]);
        // coincident and loud enough to notice: a thread from petal tip to petal tip,
        // a curve that sags 14 units below the midpoint.
        if (df < 0.15 && w > 0.004) {
          const p = tip(A, k), q = tip(Bf, l);
          el("path", { class: "thread", d: `M${p[0]} ${p[1]} Q ${(p[0] + q[0]) / 2} ${(p[1] + q[1]) / 2 + 14} ${q[0]} ${q[1]}`, stroke: petalColor((A.m + Bf.m) / 2, -0.4) }, threadsG);
        } else if (df < 20) {
          // beating (same window as beatIf). amt = w * 18 maps a typical pair weight
          // to a visible flicker, clamped to 1.
          B += w;
          const amt = Math.min(1, w * 18);
          const ba = beat.get(A)[k], bb = beat.get(Bf)[l];
          if (amt > ba.amt) { ba.amt = amt; ba.hz = df; }
          if (amt > bb.amt) { bb.amt = amt; bb.hz = df; }
        }
      }));
    }
    // draw flowers
    // heads ease toward their place at rate 7 per second (about 140 ms). sway is
    // px: a gentle 2 in the meadow; in the vase 1 + 20 * roughness, so a rough
    // bouquet sways like it is in wind and a calm one barely moves.
    // while a flower glides its label shows the ratio it chose.
    let strongest = null;
    flowers.forEach((f) => {
      const tx = f.inVase ? VX + f.lean : f.x, ty = f.inVase ? vaseY(midiOf(f.f0)) : meadowY(f.m);
      f.hx += (tx - f.hx) * (1 - Math.exp(-dt * 7)); f.hy += (ty - f.hy) * (1 - Math.exp(-dt * 7));
      const rx = f.inVase ? VX : f.x, ry = f.inVase ? MOUTH : GROUND;
      const sway = reduce ? 0 : Math.sin(t * 0.9 + f.i * 2) * (f.inVase ? 1 + R * 20 : 2);
      f.stem.setAttribute("d", `M${rx} ${ry} Q ${rx} ${(ry + f.hy) / 2} ${f.hx + sway} ${f.hy}`);
      f.head.setAttribute("transform", `translate(${(f.hx + sway).toFixed(1)} ${f.hy.toFixed(1)}) scale(${f.inVase ? 1.25 : 1})`);
      f.label.setAttribute("x", f.hx); f.label.setAttribute("y", f.hy - 30);
      f.label.textContent = f.inVase && f.ratio && Math.abs(cents(f.f0, f.target)) > 0.3 ? f.ratio : `${f.spec.name} /// ${nameOf(f.m)}`;
      f.label.setAttribute("opacity", f.inVase ? 0.75 : 0.55);
      const bs = beat.get(f);
      // the flicker: opacity dips once per beat cycle, (0.5 - 0.5 cos) of
      // 2 pi * hz * t, up to 60% deep at full amt. so the petal pulses at exactly
      // the rate the two partials beat. the hue follows the current pitch
      // (rounded to a semitone).
      f.petals.forEach((p, k) => {
        let o = 0.84;
        if (bs && bs[k].amt > 0.001) {
          if (!strongest || bs[k].amt > strongest.amt) strongest = bs[k];
          if (!reduce) o *= 1 - bs[k].amt * 0.6 * (0.5 - 0.5 * Math.cos(2 * Math.PI * bs[k].hz * t));
        }
        p.setAttribute("fill-opacity", o.toFixed(3));
        p.setAttribute("fill", petalColor(midiOf(f.f0)));
      });
    });
    // reduced motion: no flicker, so the strongest beat is said in words.
    if (reduce && strongest) whisper(`beating at ${strongest.hz.toFixed(2)} Hz`);

    // stillness: three or more, nothing beating, nothing wild, nothing moving
    // B < 0.0015 is "nothing beating" with room for faint upper partials. it must
    // hold for 1.5 s.
    const moving = inV.some((f) => Math.abs(cents(f.f0, f.target)) > 0.3);
    const wild = inV.some((f) => f.spec.wild);
    if (inV.length >= 3 && B < 0.0015 && !moving && !wild) stillFor += dt; else stillFor = 0;
    const still = stillFor > 1.5;
    if (still) found("still");
    // one morning glory
    // one flower left in a vase that held four or more: rikyū's morning glory.
    // leaving that state resets peak so it can be found again from there.
    if (!glory && inV.length === 1 && peak >= 4) { glory = true; found("glory"); }
    if (glory && inV.length !== 1) { glory = false; peak = inV.length; }
    // the poem line. the dom is only touched when the line changes.
    const want = still ? "no wind. / the vase keeps / one long breath." : glory ? "rikyū cut every morning glory in his garden but one." : "";
    if ((want !== "") !== poemOn || (want && poemEl.textContent !== want)) {
      poemOn = want !== "";
      poemEl.style.opacity = poemOn ? 1 : 0;
      if (poemOn) poemEl.textContent = want;
    }
    raf(frame);
  }
  // the tip of flower f's petal k, in svg units, for threads. same length and
  // angle as the drawn petal, scaled 1.25 in the vase. it ignores sway, so
  // threads stay steady.
  function tip(f, k) {
    const sp = f.spec, len = (7 + 22 * Math.sqrt(sp.amp[k] / sp.amp[0])) * (f.inVase ? 1.25 : 1);
    const a = ((360 * k) / sp.mult.length + 20) * Math.PI / 180;
    return [f.hx + Math.cos(a) * len, f.hy + Math.sin(a) * len];
  }
  whisperFor();
  raf(frame);

  // index.html#demo plays the toy by itself: G, D, B (stillness), then E,
  // then everything back but the asagao (one morning glory)
  // the clicks are real click events, so the demo runs exactly the same code as
  // a visitor. flowers: 0 kikyō G, 1 nadeshiko D, 2 asagao B, 3 yamabuki E.
  // times in ms. there is no gesture, so the demo is silent unless sound is on.
  if (location.hash === "#demo") {
    const seq = [[0, 600], [1, 2600], [2, 4600], [3, 12000], [0, 17000], [1, 18000], [3, 19000]];
    seq.forEach(([i, ms]) => setTimeout(() => flowers[i].g.dispatchEvent(new MouseEvent("click")), ms));
  }

  // ---------- night: the colophon's fireflies ----------
  // fireflies is filled by toVase(). it is declared down here, but toVase only
  // runs from clicks and timers, after this whole block has run, so it exists by then.
  const fireflies = [];
  const flies = $("flies");
  if (flies) {
    const dots = [];
    const night = flies.parentElement;
    // fireflies are made when the night comes into view (20% visible), from the
    // partials collected so far, at most 40. dots are only added, never removed,
    // so scrolling back after a new bouquet adds its partials. each dot keeps its
    // partial: hovering it plays it, quietly.
    const io = new IntersectionObserver((es) => es.forEach((e) => {
      if (!e.isIntersecting) return;
      // the partials you put in the vase today, or a few of G3's if none
      const src = fireflies.length ? fireflies : [1, 2, 3, 4, 5, 6].map((k) => ({ f: 196 * k, m: 55 }));
      while (dots.length < Math.min(40, src.length)) {
        const d = src[dots.length];
        const c = document.createElementNS(NS, "circle");
        c.setAttribute("r", 2.6); c.setAttribute("class", "fly");
        c.setAttribute("fill", petalColor(d.m, 0.3));
        flies.appendChild(c);
        const s = { c, d, x: Math.random(), y: Math.random(), seed: Math.random() * 100, lit: 0 };
        c.addEventListener("pointerenter", () => { s.lit = 1; blip(d.f, 0.08, 0.9); });
        dots.push(s);
      }
    }), { threshold: 0.2 });
    io.observe(night);
    // positions are 0..1 of the footer, wrapped with % 1, then scaled to its px
    // size so resizing just works. drift is a slow per-dot sine. the blink is a
    // sine raised to the 8th power: mostly dim, then a short flash, like a
    // firefly. lit (from hover) decays by 0.02 per frame. reduced motion: still,
    // steady dots.
    const fly = (now) => {
      const t = now / 1000, W = night.clientWidth, H = night.clientHeight;
      dots.forEach((s) => {
        if (!reduce) { s.x += Math.sin(t * 0.3 + s.seed) * 0.0004; s.y += Math.cos(t * 0.27 + s.seed * 2) * 0.0004; }
        s.lit = Math.max(0, s.lit - 0.02);
        const blink = reduce ? 0.6 : 0.35 + 0.65 * Math.max(s.lit, Math.pow(0.5 + 0.5 * Math.sin(t * 0.8 + s.seed), 8));
        s.c.setAttribute("cx", (s.x % 1) * W); s.c.setAttribute("cy", (s.y % 1) * H);
        s.c.setAttribute("opacity", blink.toFixed(3));
        s.c.setAttribute("r", (2.4 + 3 * s.lit).toFixed(2));
      });
      raf(fly);
    };
    raf(fly);
  }
})();

// ---------------------------------------------------------------------------
// system design (09): pick something that happens, see its path through the code
// ---------------------------------------------------------------------------
(() => {
  "use strict";
  // the map of the chuck program. NODES and EVENTS are plain data; the html
  // only has the buttons, so changing the story means editing these two tables.
  const root = document.getElementById("sys");
  if (!root) return;
  // links on the card go to the file on github. parts in SOUND are drawn in
  // vermilion in the path, since they are where sound is made.
  const GH = "https://github.com/EvelynBunnyDev/256a-final-kanon/blob/main/code/";
  const SOUND = new Set(["FlowerVoice", "Mixer"]);

  // each part: its file, what it does, what it reads and what it changes
  const NODES = {
    Input: ["main.ck", "turns your hand into commands: pick, drop, tune, hold the vase. the autopilot in the video drives the same commands with a virtual hand.", "the mouse, the keys", "Meadow, Vase, Levels"],
    Meadow: ["garden.ck", "eleven plots that grow, scatter and regrow. the flowers nearest your hand hum louder.", "Sky (season)", "Flower"],
    Vase: ["garden.ck", "compares every partial of every flower in it with every other, once a frame. about 1,300 pairs with seven flowers.", "Flower.partialHz()", "Flower (beatHz, link), tension"],
    Acoustics: ["acoustics.ck", "the five species and the math: sethares roughness and the table of just ratios.", "two frequencies", "nothing (it only answers)"],
    Flower: ["flower.ck", "the picture of one tone. petal k is partial k. it owns a FlowerVoice and tells it three numbers.", "Sky, its own beatHz", "FlowerVoice (level, pan, wet)"],
    Levels: ["levels.ck", "the day: dawn to night, the seasons, letting go, the five hidden things, keepsakes.", "Vase (stillFor, tension)", "Sky, Mixer (wind)"],
    Sky: ["flower.ck", "shared state. time, night, wind, stillness, season. everything visual reads it.", "nothing", "nothing (it's read)"],
    Paper: ["garden.ck", "the room: washi, alcove, river, grass, loose petals and fireflies.", "Sky", "the screen"],
    FlowerVoice: ["sound.ck", "up to eight sines through one envelope and a pan, plus a plucked string for picking.", "level, pan, wet", "Mixer"],
    Mixer: ["sound.ck", "dry and reverb busses, the wind noise, grain clouds, a limiter and the recorder.", "every voice, wind amount", "your speakers"],
  };

  // each event: the parts it passes through, in order, with what happens there
  const EVENTS = {
    pick: [
      ["Input", "your click lands inside a flower's head: <code>pick(id)</code>"],
      ["Meadow", "the plot is emptied: <code>vacate(f)</code>"],
      ["Flower", "its state becomes HELD and it follows your hand"],
      ["FlowerVoice", "<code>pluck(0.85)</code> rings the string once"],
      ["Mixer", "the pluck goes out dry and into the reverb"],
    ],
    vase: [
      ["Input", "you let go over the alcove: <code>vase.add(f, x)</code>"],
      ["Vase", "it waits 1.2 s, then <code>negotiate()</code> starts"],
      ["Acoustics", "every just ratio to every earlier flower within 35 cents is a candidate"],
      ["Vase", "it keeps the one that beats least with everyone"],
      ["Flower", "the head glides to its new height (height is pitch)"],
      ["FlowerVoice", "the sines glide with it"],
    ],
    beat: [
      ["Vase", "two partials are 0.15 to 20 Hz apart"],
      ["Acoustics", "<code>rough()</code> scores how rough that pair sounds"],
      ["Flower", "both petals flicker at exactly that gap, in hertz"],
      ["Levels", "the bouquet's total roughness becomes the wind"],
      ["Mixer", "<code>wind()</code> opens a band of noise"],
      ["Paper", "the grass reads the same wind from Sky and sways"],
      ["FlowerVoice", "nothing is sent here. the beating you hear is the two sines adding up"],
    ],
    still: [
      ["Vase", "three or more flowers, no pair beating, nothing moving: <code>stillFor</code> counts up"],
      ["Levels", "after 1.5 s: stillness is found and a line of words appears"],
      ["Sky", "<code>still</code> eases to 1"],
      ["Paper", "the grass, ripples and petals all multiply their motion by (1 − still)"],
      ["Mixer", "the wind is multiplied by the same number, so it stops too"],
    ],
    letgo: [
      ["Input", "you hold the vase for 1.4 s"],
      ["Levels", "<code>letGo()</code>: the bouquet goes down the river and dusk starts"],
      ["Flower", "each one scatters and fades"],
      ["Mixer", "<code>cloud()</code> plays its partials back as short grains"],
      ["Paper", "the fireflies remember those partials and blink them that night"],
    ],
  };

  // tabs are the event buttons, nodes the part buttons on the map, path the
  // numbered list of hops, card the detail panel for one part. timers holds the
  // pending hops so a new choice can cancel them.
  const tabs = [...root.querySelectorAll("[data-ev]")];
  const nodes = [...root.querySelectorAll("[data-node]")];
  const path = root.querySelector(".sys-path");
  const card = root.querySelector(".sys-card");
  let timers = [];

  // play one event: clear the map and the list, then add one hop every 260 ms.
  // "on" stays lit to show the path so far, "now" marks the current hop.
  // cancelling the old timers first keeps two events from interleaving when
  // tabs are clicked fast. the html comes from the strings above, never from input.
  const show = (ev) => {
    timers.forEach(clearTimeout); timers = [];
    tabs.forEach((t) => t.setAttribute("aria-selected", t.dataset.ev === ev));
    nodes.forEach((n) => n.classList.remove("on", "now"));
    path.innerHTML = "";
    EVENTS[ev].forEach(([name, what], i) => {
      timers.push(setTimeout(() => {
        const li = document.createElement("li");
        if (SOUND.has(name)) li.className = "snd";
        li.innerHTML = `<b>${name}</b><span>${what}</span>`;
        path.appendChild(li);
        nodes.forEach((n) => n.classList.remove("now"));
        const n = nodes.find((x) => x.dataset.node === name);
        n.classList.add("on", "now");
      }, i * 260));
    });
  };

  // show a part's card (file, what it does, reads, changes). clicking the same
  // part again closes it. aria-pressed marks the open one.
  const open = (name) => {
    const [file, does, reads, writes] = NODES[name];
    const same = card.dataset.name === name && !card.hidden;
    nodes.forEach((n) => n.setAttribute("aria-pressed", !same && n.dataset.node === name));
    if (same) { card.hidden = true; return; }
    card.dataset.name = name;
    card.innerHTML = `<h4>${name}<a href="${GH}${file}">${file}</a></h4><p>${does}</p>` +
      `<p><span class="k">reads</span>${reads}</p><p><span class="k">changes</span>${writes}</p>`;
    card.hidden = false;
  };

  // wire up, and start on "pick" so the map is never empty.
  tabs.forEach((t) => t.addEventListener("click", () => show(t.dataset.ev)));
  nodes.forEach((n) => { n.setAttribute("aria-pressed", "false"); n.addEventListener("click", () => open(n.dataset.node)); });
  show("pick");
})();
