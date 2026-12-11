// planner.js: decides what the blob does next in the widget and turns the plan into "reels".
// Shared by the widget (JavaScriptCore) and the test tools (node, browser emulator).
// plan(jsonInput) -> jsonOutput. Input: {now, tz, state, taps:[{t, spot}]}. Output: {entries, state}.
// A reel is one timeline entry: a period P (seconds) and sprites whose visibility windows are given
// in seconds from the reel start. Walkers move smoothly by rotation (see the Swift renderer).

var MAN = null, G = null;
var W, H, S, KW, GY, BX, LX, LRX, XMIN, XMAX, V_WALK, V_PUSH;
var ITEMS = ['cheese', 'duck', 'ball', 'sock', 'shoe'];
var THINK = ['Hm.', 'Why am I gray?', 'Is that the moon?', 'I want cheese.', 'Where did I put my pocket?', 'Is the floor hot?',
  'I forgot what I forgot.', 'What is a Tuesday?'];
var COLS = 7;
var BUDGET = 9e6;           // decoded bytes of all images in one reel (the widget process is capped near 30 MB)
var MAXSPR = 52;            // layers per reel: each one is a masked, turning view the Home Screen redraws every frame
var MAXREEL = 13;           // seconds of content per reel
var SLACK = 2.2;            // extra seconds each reel keeps playing in case the next entry is late
var PERIODS = [2.4, 3, 3.6, 4, 4.8, 5, 6, 7.2, 8, 9, 9.6, 10, 12, 14.4, 15, 16, 18];
var HORIZON = 240;          // seconds of activity per timeline
var PW_WALK = 14400, PW_PUSH = 14400;

function setManifest(json) {
  MAN = typeof json === 'string' ? JSON.parse(json) : json;
  G = MAN.geo; W = G.W; H = G.H; S = G.S; KW = G.KW; GY = G.gy; BX = G.BX; LX = G.LX; LRX = G.LRX;
  XMIN = KW * .4; XMAX = W - KW * .4; V_WALK = S * .5; V_PUSH = S * .3;
  for (var k in MAN.clips) { var c = MAN.clips[k]; c.len = c.slots.length * c.dt; }
  return 'ok';
}

function rngFrom(seed) {
  var a = seed >>> 0;
  return function () { a |= 0; a = a + 0x6D2B79F5 | 0; var t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
}
function clone(o) { return JSON.parse(JSON.stringify(o)); }
function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
function newWorld() { return { x: W / 2, face: 1, away: false, side: -1, pocket: null, items: [], peel: null, dark: false, nid: 1, recent: [] }; }
var GOOFS = ['bonk', 'sneeze', 'hic', 'snooze', 'stare', 'spin', 'idea', 'trip', 'balloon', 'gum', 'rain', 'plane', 'ribbon', 'noodle', 'melt',
  'sing', 'knock', 'juggle', 'cartwheel', 'shadow', 'selfie', 'bubbles', 'yoyo', 'blep', 'zen', 'peek'];

function applyOp(w, op) {
  if (op.op === 'add') { if (!w.items.some(function (i) { return i.id === op.it.id; })) w.items.push(clone(op.it)); }
  else if (op.op === 'rm') w.items = w.items.filter(function (i) { return i.id !== op.id; });
  else if (op.op === 'peel') w.peel = { x: op.x };
  else if (op.op === 'unpeel') w.peel = null;
  else if (op.op === 'dark') w.dark = op.on;
}

// ---------------------------------------------------------------- simulation of what he does
function Sim(t, w, rng, tz) { this.t = t; this.w = clone(w); this.rng = rng; this.segs = []; this.ops = []; this.tz = tz || 0; }
Sim.prototype.r = function (a, b) { return a + (b - a) * this.rng(); };
Sim.prototype.pick = function (a) { return a[Math.floor(this.rng() * a.length)]; };
Sim.prototype.op = function (t, o) { o.t = t; this.ops.push(o); };
Sim.prototype.seg = function (s) { s.w0 = clone(this.w); this.segs.push(s); this.t = s.t1; return s; };
Sim.prototype.idle = function (d) {
  if (this.w.away) { this.seg({ ty: 'away', t0: this.t, t1: this.t + d }); return; }
  this.seg({ ty: 'idle', x: this.w.x, face: this.w.face, dark: this.w.dark, t0: this.t, t1: this.t + d });
};
Sim.prototype.walkTo = function (x1, spr, v) {
  var w = this.w, dx = x1 - w.x;
  if (Math.abs(dx) < .5) return;
  v = v || V_WALK; var face = dx > 0 ? 1 : -1;
  this.seg({ ty: 'walk', spr: spr || 'walk', x0: w.x, x1: x1, face: face, v: v, t0: this.t, t1: this.t + Math.abs(dx) / v });
  w.x = x1; w.face = face;
};
Sim.prototype.clip = function (name, extra) {
  var c = MAN.clips[name], w = this.w, t0 = this.t, face = w.face, self = this;
  if (!c) return;
  var s = { ty: 'clip', name: name, x: w.x, face: face, t0: t0, t1: t0 + c.len, say: [] };
  if (extra) for (var k in extra) s[k] = extra[k];
  c.events.forEach(function (e) {
    if (e.k === 'land' && e.nm !== 'puddle') {
      var it = { k: e.nm, x: clamp(w.x + face * e.x, 14, W - 14), id: w.nid++ };
      self.op(t0 + e.t, { op: 'add', it: it });
    } else if (e.k === 'peel') self.op(t0 + e.t, { op: 'peel', x: clamp(w.x + face * e.x, 16, W - 16) });
    else if (e.k === 'dark') self.op(t0 + e.t, { op: 'dark', on: e.on });
    else if (e.k === 'say') s.say.push({ t: t0 + e.t, text: e.text, d: e.d });
  });
  if (s.take != null && c.pickups.length) this.op(t0 + c.pickups[0], { op: 'rm', id: s.take });
  if (name === 'slip') this.op(t0, { op: 'unpeel' });
  this.seg(s);
  w.x = clamp(w.x + face * c.endDx, -KW, W + KW); w.face = face * (c.endFace < 0 ? -1 : 1);
  // settle the world changes of this clip now (ops are also kept for timing)
  this.ops.forEach(function (o) { if (o.t <= self.t + 1e-6 && !o.done) { applyOp(w, o); o.done = true; } });
};
Sim.prototype.loopClip = function (name, d) {
  var c = MAN.clips[name], w = this.w; if (!c) return;
  this.seg({ ty: 'clip', name: name, loop: true, x: w.x, face: w.face, t0: this.t, t1: this.t + d, say: [] });
};
Sim.prototype.nap = function () {
  var c = MAN.clips.nap_loop; if (!c || !MAN.clips.nap_in) { this.clip('snooze'); return; }
  this.ahead(S * .5); this.clip('nap_in'); this.loopClip('nap_loop', c.len * (2 + Math.floor(this.rng() * 3))); this.clip('nap_out');
};
Sim.prototype.ahead = function (d) { var w = this.w, x2 = w.x + w.face * d; if (x2 < KW * .45 || x2 > W - KW * .45) w.face = -w.face; };
Sim.prototype.flush = function () { var w = this.w, self = this; this.ops.forEach(function (o) { if (!o.done) { applyOp(w, o); o.done = true; } }); };
Sim.prototype.say = function (text, d) { var s = this.segs[this.segs.length - 1]; if (s) (s.say = s.say || []).push({ t: s.t0 + .1, text: text, d: d || 2.4 }); };
Sim.prototype.hour = function () { var h = Math.floor(((this.t + this.tz) % 86400) / 3600); return h < 0 ? h + 24 : h; };

Sim.prototype.freeX = function (noLakeZone) {
  var w = this.w, x = 0;
  for (var n = 0; n < 16; n++) {
    x = this.r(W * .16, W * .84);
    var bad = Math.abs(x - BX) < S * .3 || w.items.some(function (i) { return Math.abs(i.x - x) < S * .45; }) ||
      (w.peel && Math.abs(w.peel.x - x) < S * .45);
    if (!bad) break;
  }
  return x;
};
Sim.prototype.exitRoom = function (spr) {
  var xo = this.w.x < W / 2 ? -KW * .75 : W + KW * .75;
  this.walkTo(xo, spr); this.w.away = true; this.w.side = xo < 0 ? -1 : 1; this.w.pocket = null;
};
Sim.prototype.enterRoom = function (spr, x1, v, side) {
  side = side || this.w.side;
  this.w.x = side < 0 ? -KW * .75 : W + KW * .75; this.w.away = false;
  this.walkTo(x1, spr, v);
};
Sim.prototype.faceForThrow = function (dx) {
  var w = this.w;
  if (w.x + w.face * dx < 24 || w.x + w.face * dx > W - 24) w.face = -w.face;
};

// what he does on his own
Sim.prototype.fetch = function (kind) {
  var w = this.w;
  this.exitRoom('walk');
  if (this.rng() < .4) this.say(this.pick(['Wait here.', 'Be right back.', 'I have an idea.']), 1.8);
  this.seg({ ty: 'away', t0: this.t, t1: this.t + this.r(2.4, 4.2) });
  if (kind === 'box') {
    var side = w.side, x1 = side < 0 ? BX - S * .55 : BX + S * .55;
    this.enterRoom('push', x1, V_PUSH);
    w.face = side < 0 ? 1 : -1;
    this.clip('climb');
    return;
  }
  if (kind === 'puddle') {
    var sd = w.side, xs = LX + sd * (LRX + KW * .2);
    w.pocket = 'puddle'; this.enterRoom('walk_puddle', xs); w.face = -sd;
    this.clip('lake_chain'); w.pocket = null;
    return;
  }
  w.pocket = kind;
  var x1b = kind === 'can' ? this.r(W * .3, W * .7) : this.freeX();
  this.enterRoom('walk_' + kind, x1b);
  if (kind === 'banana') { this.faceForThrow(-S * .6); this.clip('unpocket_banana'); }
  else if (kind === 'can') this.clip('unpocket_can');
  else { this.faceForThrow(S * .72); this.clip('unpocket_' + kind); }
  w.pocket = null;
};
Sim.prototype.tidy = function (it, fromTap) {
  var w = this.w;
  if (!it) it = w.items[0];
  if (!it) return;
  var d = it.x >= w.x ? 1 : -1, stand = clamp(it.x - d * S * .5, XMIN, XMAX);
  if (Math.abs(stand - it.x) < S * .3) { d = -d; stand = clamp(it.x - d * S * .5, XMIN, XMAX); }
  this.walkTo(stand, 'walk');
  w.face = it.x >= w.x ? 1 : -1;
  this.clip('stash_' + it.k, { take: it.id });
  w.pocket = it.k;
  this.exitRoom('walk_' + it.k);
  this.seg({ ty: 'away', t0: this.t, t1: this.t + this.r(2.4, 4.2) });
  if (this.rng() < .5 && w.items.length < 2) {
    var k = this.pick(ITEMS); w.pocket = k;
    this.enterRoom('walk_' + k, this.freeX()); this.faceForThrow(S * .72); this.clip('unpocket_' + k); w.pocket = null;
  } else this.enterRoom('walk', this.r(W * .35, W * .65));
};
Sim.prototype.goof = function (g) {
  var w = this.w;
  if (g === 'bonk') { if (Math.abs(w.x - W / 2) > 3) this.walkTo(W / 2); this.clip('bonk'); return; }
  if (g === 'sneeze') { var c = MAN.clips.sneeze; if (w.x + w.face * c.endDx < XMIN || w.x + w.face * c.endDx > XMAX) w.face = -w.face; this.clip('sneeze'); return; }
  if (g === 'trip') { var tx = this.freeX(); if (Math.abs(tx - w.x) < S * .8) tx = w.x < W / 2 ? W * .75 : W * .25; this.walkTo((w.x + tx) / 2); this.clip('trip'); return; }
  if (!MAN.clips[g]) { this.clip('bonk'); return; }
  if (g === 'knock' || g === 'blep' || g === 'plane') { if (w.x < W * .3 || w.x > W * .7) this.walkTo(this.r(W * .38, W * .62)); }
  else if (g === 'noodle') { if (Math.abs(w.x - BX) > 3) this.walkTo(BX); }
  else if (g === 'peek') {
    var sd = w.x > W / 2 ? 1 : -1, xp = sd > 0 ? W - KW * .6 : KW * .6;
    this.walkTo(xp); w.face = sd;
  }
  else if (g === 'rain' || g === 'shadow') this.ahead(S * .62);
  else if (g === 'cartwheel') this.ahead(S * 1.15);
  else if (g === 'ribbon') this.ahead(S * 1.25);
  else if (g === 'bubbles') this.ahead(S * 1.0);
  else if (g === 'yoyo') this.ahead(S * .8);
  else if (g === 'balloon') this.ahead(S * .5);
  this.clip(g);
};
Sim.prototype.pickGoof = function () {
  var w = this.w, rec = w.recent || [], self = this;
  var pool = GOOFS.filter(function (g) { return MAN.clips[g] && rec.indexOf(g) < 0; });
  if (!pool.length) pool = GOOFS.filter(function (g) { return MAN.clips[g]; });
  var g = this.pick(pool);
  rec.push(g); while (rec.length > 8) rec.shift(); w.recent = rec;
  return g;
};
Sim.prototype.step = function () {
  var w = this.w, self = this;
  this.flush();
  if (w.away) { this.enterRoom('walk', this.r(W * .4, W * .6)); return; }
  if (w.dark) { this.walkTo(BX, 'walk_dark'); this.clip('reach_dark'); this.flush(); return; }
  if (w.pocket) {
    var k = w.pocket;
    if (k === 'puddle' || k === 'box') { w.pocket = null; return; }
    if (k === 'banana') this.clip('unpocket_banana'); else if (k === 'can') this.clip('unpocket_can');
    else { this.faceForThrow(S * .72); this.clip('unpocket_' + k); }
    w.pocket = null; return;
  }
  var n = w.items.length + (w.peel ? 1 : 0);
  if (w.items.length && (w.items.length >= 2 || n >= 3)) { this.tidy(); return; }
  var night = (function (h) { return h >= 23 || h < 6; })(this.hour());
  var o;
  if (night) o = [['nap', 26], ['snooze', 16], ['fid_yawn', 12], ['fid_stretch', 6], ['think', 5], ['walk', 6], ['zen', 4], ['rest', 30]];
  else {
    o = [['walk', 10], ['reach', 6], ['fid', 13], ['think', 4], ['goof', 44], ['nap', 2]];
    if (n < 2) o.push(['fetch', 15]);
    if (!w.peel && w.items.length < 2) o.push(['banana', 6]);
    if (n < 2) o.push(['box', 5]);
    var lakeFree = !w.peel && !w.items.some(function (i) { return Math.abs(i.x - LX) < LRX + S * .2; });
    if (lakeFree) o.push(['lake', 7]);
    o.push(['spray', 3]);
    if (w.peel) o.push(['slip', 12]);
    o.push(['leave', 2]);
  }
  var tot = 0, c = 0, ch = o[0][0], i;
  o.forEach(function (x) { tot += x[1]; });
  var r = this.rng() * tot;
  for (i = 0; i < o.length; i++) { c += o[i][1]; if (r < c) { ch = o[i][0]; break; } }
  if (ch === 'walk') this.walkTo(this.freeX());
  else if (ch === 'rest') this.idle(this.r(6, 14));
  else if (ch === 'reach') { this.walkTo(BX); this.clip('reach'); }
  else if (ch === 'fid') this.clip('fid_' + this.pick(['hop', 'wiggle', 'yawn', 'look', 'stretch', 'dance', 'wave']));
  else if (ch === 'think') { this.clip('think'); this.say(this.pick(THINK), 2.3); }
  else if (ch === 'goof') this.goof(this.pickGoof());
  else if (ch === 'nap') this.nap();
  else if (ch === 'zen') this.clip('zen');
  else if (ch === 'fetch') this.fetch(this.pick(ITEMS));
  else if (ch === 'banana') this.fetch('banana');
  else if (ch === 'box') this.fetch('box');
  else if (ch === 'lake') this.fetch('puddle');
  else if (ch === 'spray') this.fetch('can');
  else if (ch === 'slip') {
    var px = w.peel.x, d = px >= w.x ? 1 : -1, end = px + d * MAN.clips.slip.endDx;
    if (end < XMIN || end > XMAX || Math.abs(px - w.x) < 4) { this.walkTo(this.freeX()); return; }
    this.walkTo(px); this.clip('slip');
  }
  else if (ch === 'leave') { this.exitRoom('walk'); this.seg({ ty: 'away', t0: this.t, t1: this.t + this.r(4, 8) }); this.w.side = this.rng() < .5 ? -1 : 1; this.enterRoom('walk', this.r(W * .4, W * .6)); }
  else this.clip(ch);
  if (!this.w.away) this.idle(night ? this.r(3, 7) : this.r(1.2, 3.2));
};

// world at time s according to a stored plan
function worldAt(state, s) {
  var segs = state.segs, seg = null, i;
  for (i = 0; i < segs.length; i++) if (segs[i].t0 <= s && s < segs[i].t1) { seg = segs[i]; break; }
  if (!seg) {
    var w0 = clone(state.endWorld);
    return { w: w0, seg: null };
  }
  var w = clone(seg.w0);
  state.ops.forEach(function (o) { if (o.t <= s && o.t >= seg.t0 - 1e-6) applyOp(w, o); });
  if (seg.ty === 'walk') { var u = (s - seg.t0) / (seg.t1 - seg.t0); w.x = seg.x0 + (seg.x1 - seg.x0) * u; w.face = seg.face; w.away = (w.x < -KW * .5 || w.x > W + KW * .5); }
  else if (seg.ty === 'clip') {
    var c = MAN.clips[seg.name], u2 = (s - seg.t0) / c.len;
    w.face = seg.face; w.x = u2 > .5 ? clamp(seg.x + seg.face * c.endDx, XMIN, XMAX) : seg.x;
    // things he was about to drop land right away
    state.ops.forEach(function (o) { if (o.t > s && o.t < seg.t1 && o.op === 'add') applyOp(w, o); });
  } else if (seg.ty === 'away') w.away = true;
  else { w.x = seg.x; w.face = seg.face; }
  if (!w.away) w.x = clamp(w.x, XMIN, XMAX);
  return { w: w, seg: seg };
}

// ---------------------------------------------------------------- reels
function imgBytes(px) { return px[0] * px[1] * 4; }
function addWin(map, key, info, s, e) {
  if (e - s < 1e-4) return;
  var m = map[key];
  if (!m) { m = map[key] = info; m.win = []; }
  m.win.push([s, e]);
}
function mergeWins(wins, P) {
  wins.sort(function (a, b) { return a[0] - b[0]; });
  var out = [];
  wins.forEach(function (w) {
    var s = Math.max(0, w[0]), e = Math.min(P, w[1]);
    if (e - s < 1e-4) return;
    if (out.length && s <= out[out.length - 1][1] + 1e-4) out[out.length - 1][1] = Math.max(out[out.length - 1][1], e);
    else out.push([s, e]);
  });
  return out.map(function (w) { return [+w[0].toFixed(4), +w[1].toFixed(4)]; });
}
function framePlace(fr, x, face) {
  var r = fr.r, px = face > 0 ? x + r[0] : x - r[0] - r[2];
  return { f: fr.f, x: +px.toFixed(2), y: +(GY + r[1]).toFixed(2), w: r[2], h: r[3], fl: face < 0 ? 1 : 0, px: fr.px };
}

function Reel(t, P) { this.t = t; this.P = P; this.sp = {}; this.walkers = []; this.files = {}; this.plate = null; this.dim = false; }
Reel.prototype.rel = function (abs) { return abs - this.t; };
Reel.prototype.put = function (place, s, e, extra) {
  var key = place.f + '|' + place.x + '|' + place.y + '|' + place.fl + (extra && extra.dim ? '|d' : '');
  var info = { f: place.f, x: place.x, y: place.y, w: place.w, h: place.h, fl: place.fl, z: extra && extra.z != null ? extra.z : 1 };
  if (extra && extra.dim) info.dim = 1;
  addWin(this.sp, key, info, s, e);
  this.files[place.f] = place.px;
};
// frames of a clip that start at absolute time cs, shown between absolute a and b
Reel.prototype.clipFrames = function (name, cs, a, b, x, face, loop) {
  var c = MAN.clips[name], dt = c.dt, n = c.slots.length;
  a = Math.max(a, this.t); b = Math.min(b, this.t + this.P);
  if (b <= a) return;
  var k0 = Math.floor((a - cs) / dt + 1e-9), k1 = Math.ceil((b - cs) / dt - 1e-9);
  for (var k = k0; k < k1; k++) {
    var idx = loop ? ((k % n) + n) % n : k;
    if (idx < 0 || idx >= n) continue;
    var si = c.slots[idx]; if (si == null || si === -1) continue;
    var s = Math.max(a, cs + k * dt), e = Math.min(b, cs + (k + 1) * dt), list = typeof si === 'number' ? [si] : si;
    for (var q = 0; q < list.length; q++) this.put(framePlace(c.frames[list[q]], x, face), this.rel(s), this.rel(e));
  }
};
Reel.prototype.word = function (text, cx, cy, ts) {
  var wd = MAN.words[text]; if (!wd) return;
  var mw = 0; wd.frames.forEach(function (f) { mw = Math.max(mw, f.r[2]); });
  // keep the word inside the room while it is fully visible (it floats up and fades in its last third)
  var top = 0; for (var q = 0; q <= 10 && q < wd.slots.length; q++) if (wd.slots[q] >= 0) top = Math.min(top, wd.frames[wd.slots[q]].r[1]);
  var half = mw / 2.4, x = clamp(cx, 4 + half, W - 4 - half), y = Math.max(3 - top, cy);
  // every other frame: words read the same at 7.5 fps and cost half the layers
  for (var k = 0; k < wd.slots.length; k += 2) {
    var si = wd.slots[k]; if (si < 0) continue;
    var fr = wd.frames[si], s = ts + k * wd.dt, e = s + 2 * wd.dt;
    if (e <= this.t || s >= this.t + this.P) continue;
    this.put({ f: fr.f, x: +(x + fr.r[0]).toFixed(2), y: +(y + fr.r[1]).toFixed(2), w: fr.r[2], h: fr.r[3], fl: 0, px: fr.px },
      this.rel(Math.max(s, this.t)), this.rel(Math.min(e, this.t + this.P)), { z: 2 });
  }
};
Reel.prototype.bubble = function (text, bx, ts, d) {
  var b = MAN.bubbles[text]; if (!b) return;
  var left = bx < W * .55 ? Math.min(bx + KW * .3, W - 8 - b.bw) : Math.max(8, bx - KW * .3 - b.bw);
  left = Math.max(8, left);
  var top = Math.max(8, GY - S * .66 - b.bh);
  var s = Math.max(ts, this.t), e = Math.min(ts + d, this.t + this.P);
  if (e <= s) return;
  this.put({ f: b.f, x: +(left + b.r[0]).toFixed(2), y: +(top + b.r[1]).toFixed(2), w: b.r[2], h: b.r[3], fl: 0, px: b.px }, this.rel(s), this.rel(e), { z: 2 });
};
Reel.prototype.walker = function (seg, a, b) {
  var c = MAN.clips[seg.spr]; if (!c) return;
  a = Math.max(a, this.t); b = Math.min(b, this.t + this.P);
  if (b <= a) return;
  var dir = seg.x1 >= seg.x0 ? 1 : -1, xm = dir > 0 ? seg.x0 : W - seg.x0;
  var cyc = c.len, sprites = {};
  for (var k = 0; k < c.slots.length; k++) {
    var si = c.slots[k]; if (si == null || si === -1) continue;
    var list = typeof si === 'number' ? [si] : si;
    for (var q = 0; q < list.length; q++) {
      var pl = framePlace(c.frames[list[q]], xm, 1);
      var key = pl.f + '|' + pl.x + '|' + pl.y;
      if (!sprites[key]) sprites[key] = { f: pl.f, x: pl.x, y: pl.y, w: pl.w, h: pl.h, fl: 0, win: [] };
      sprites[key].win.push([k * c.dt, (k + 1) * c.dt]);
      this.files[pl.f] = pl.px;
    }
  }
  var list = Object.keys(sprites).map(function (k) { var s = sprites[k]; s.win = mergeWins(s.win, cyc); return s; });
  var Pw = seg.v < V_WALK * .8 ? PW_PUSH : PW_WALK;
  var R = seg.v * Pw / (2 * Math.PI) - (85 - GY);   // pivot so that the floor line moves at speed v
  this.walkers.push({ ts: seg.t0, x0: +seg.x0.toFixed(2), dir: dir, Pw: Pw, R: +R.toFixed(2), cyc: cyc, sprites: list,
    win: [[+this.rel(a).toFixed(4), +this.rel(b).toFixed(4)]], dim: seg.spr.indexOf('dark') >= 0 ? 0 : 0 });
};
Reel.prototype.bytes = function () { var t = 0; for (var f in this.files) t += imgBytes(this.files[f]); return t; };
Reel.prototype.count = function () { var n = this.walkers.reduce(function (a, w) { return a + w.sprites.length; }, 0); for (var k in this.sp) n++; return n; };
Reel.prototype.over = function () { return this.bytes() > BUDGET || this.count() > MAXSPR; };
Reel.prototype.out = function () {
  var self = this, sprites = [];
  for (var k in this.sp) { var s = this.sp[k]; s.win = mergeWins(s.win, this.P); if (s.win.length) sprites.push(s); }
  sprites.forEach(function (s) { if (s.win.length === 1 && s.win[0][0] <= 1e-3 && s.win[0][1] >= self.P - 1e-3) delete s.win; });
  return { t: +this.t.toFixed(4), P: this.P, plate: this.plate, sprites: sprites, walkers: this.walkers, mb: +(this.bytes() / 1e6).toFixed(2) };
};

function layerOrder(sp) { return sp; }

// draw [t, t+P) of the plan into a reel; content up to e, slack after that
function fillReel(R0, segs, ops, e) {
  var t = R0.t, P = R0.P, tEnd = t + P;
  // world at reel start for room things
  var dark = false;
  // room: dark or light (reels are split at dark changes)
  var wStart = null;
  for (var i = 0; i < segs.length; i++) if (segs[i].t0 <= t + 1e-6 && t < segs[i].t1 - 1e-6) { wStart = segs[i].w0; break; }
  if (!wStart) wStart = segs.length ? segs[segs.length - 1].w0 : newWorld();
  var w = clone(wStart);
  var segForT = null;
  for (i = 0; i < segs.length; i++) if (segs[i].t0 <= t + 1e-6 && t < segs[i].t1 - 1e-6) { segForT = segs[i]; break; }
  ops.forEach(function (o) { if (segForT && o.t >= segForT.t0 - 1e-6 && o.t <= t + 1e-6) applyOp(w, o); });
  dark = w.dark;
  R0.plate = dark ? MAN.room.plate_dark.f : MAN.room.plate_light.f;
  R0.files[R0.plate] = [Math.round(MAN.room.plate_light.px[0]), Math.round(MAN.room.plate_light.px[1])];
  // bulb loop with absolute phase
  if (!dark) {
    var bl = MAN.room.bulb, STEP = 4, n = Math.floor(bl.slots.length / STEP), bdt = bl.dt * STEP;
    var k0 = Math.floor(t / bdt), k1 = Math.ceil(tEnd / bdt);
    for (var k = k0; k < k1; k++) {
      var fr = bl.frames[bl.slots[(((k % n) + n) % n) * STEP]];
      var s = Math.max(t, k * bdt), ee = Math.min(tEnd, (k + 1) * bdt);
      R0.put({ f: fr.f, x: fr.r[0], y: fr.r[1], w: fr.r[2], h: fr.r[3], fl: 0, px: fr.px }, s - t, ee - t, { z: 0 });
    }
  }
  // floor things: present at t or added later; removed at their op time
  var things = {};
  w.items.forEach(function (it) { things['i' + it.id] = { k: it.k, x: it.x, s: t, e: tEnd }; });
  if (w.peel) things.peel = { k: 'peel', x: w.peel.x, s: t, e: tEnd };
  ops.forEach(function (o) {
    if (o.t <= t + 1e-6 || o.t >= tEnd) return;
    if (o.op === 'add' && o.t < e + SLACK) things['i' + o.it.id] = { k: o.it.k, x: o.it.x, s: o.t, e: tEnd };
    else if (o.op === 'rm' && things['i' + o.id] && o.t < e) things['i' + o.id].e = o.t;
    else if (o.op === 'peel' && o.t < e + SLACK) things.peel = { k: 'peel', x: o.x, s: o.t, e: tEnd };
    else if (o.op === 'unpeel' && things.peel && o.t < e) things.peel.e = o.t;
  });
  Object.keys(things).forEach(function (key) {
    var th = things[key], im = MAN.room.things[th.k]; if (!im) return;
    R0.put({ f: im.f, x: +(th.x + im.r[0]).toFixed(2), y: +(GY + im.r[1]).toFixed(2), w: im.r[2], h: im.r[3], fl: 0, px: im.px },
      th.s - t, th.e - t, { dim: dark, z: 0 });
  });
  // the blob
  var last = null;
  segs.forEach(function (sg) {
    if (sg.t1 <= t + 1e-6 || sg.t0 >= e - 1e-6) return;
    var a = Math.max(sg.t0, t), b = Math.min(sg.t1, e);
    drawSeg(R0, sg, a, b);
    last = sg;
  });
  // slack: keep things going until the reel period ends
  if (last && e < tEnd) {
    var sl = last;
    if (sl.ty === 'clip' && sl.t1 > e + 1e-6) {
      var cEnd = Math.min(sl.t1, e + .5);
      drawSeg(R0, sl, e, cEnd, true);
      if (cEnd < tEnd) holdAt(R0, sl.x, sl.face, sl.w0.dark || dark, cEnd, tEnd);
    } else if (sl.ty === 'walk' && sl.t1 > e + 1e-6) drawSeg(R0, sl, e, tEnd);
    else if (sl.ty === 'idle') drawSeg(R0, sl, e, tEnd);
    else if (sl.ty === 'away') { /* empty room */ }
    else {
      var wEnd = worldAfter(sl);
      if (!wEnd.away) holdAt(R0, wEnd.x, wEnd.face, dark, Math.max(e, t), tEnd);
    }
  }
}
function worldAfter(sg) {
  if (sg.ty === 'walk') return { x: sg.x1, face: sg.face, away: sg.x1 < 0 || sg.x1 > W };
  if (sg.ty === 'clip') { var c = MAN.clips[sg.name]; return { x: clamp(sg.x + sg.face * c.endDx, XMIN, XMAX), face: sg.face * (c.endFace < 0 ? -1 : 1), away: false }; }
  if (sg.ty === 'idle') return { x: sg.x, face: sg.face, away: false };
  return { away: true };
}
function holdAt(R0, x, face, dark, a, b) { R0.clipFrames(dark ? 'hold_dark' : 'hold', 0, a, b, x, face, true); }
function drawSeg(R0, sg, a, b, slack) {
  if (sg.ty === 'idle') R0.clipFrames(sg.dark ? 'idle_dark' : 'idle', 0, a, b, sg.x, sg.face, true);
  else if (sg.ty === 'walk') R0.walker(sg, a, b);
  else if (sg.ty === 'clip') {
    R0.clipFrames(sg.name, sg.t0, a, b, sg.x, sg.face, !!sg.loop);
    var c = MAN.clips[sg.name], reps = sg.loop ? Math.ceil((sg.t1 - sg.t0) / c.len - 1e-6) : 1;
    for (var n = 0; n < reps; n++) c.events.forEach(function (ev) {
      if (ev.k !== 'word') return;
      var ts = sg.t0 + n * c.len + ev.t; if (sg.loop && ts >= sg.t1) return;
      if (ts + 1 < a || ts >= b || (slack && ts >= a)) return;
      R0.word(ev.text, sg.x + sg.face * ev.x, GY + ev.y, ts);
    });
  }
  (sg.say || []).forEach(function (q) {
    if (q.t >= b || q.t + q.d <= a) return;
    var bx = sg.ty === 'walk' ? sg.x0 + (sg.x1 - sg.x0) * clamp((q.t - sg.t0) / (sg.t1 - sg.t0), 0, 1) : (sg.x != null ? sg.x : W / 2);
    R0.bubble(q.text, clamp(bx, XMIN, XMAX), q.t, q.d);
  });
}

function pickPeriod(len) { for (var i = 0; i < PERIODS.length; i++) if (PERIODS[i] >= len) return PERIODS[i]; return PERIODS[PERIODS.length - 1]; }

function buildReels(segs, ops, from, to) {
  var reels = [], t = from, guard = 0;
  var cuts = ops.filter(function (o) { return o.op === 'dark'; }).map(function (o) { return o.t; });
  while (t < to - 1e-3 && guard++ < 400) {
    // candidate ends: segment ends after t, dark cuts, limited by MAXREEL
    var ends = [];
    segs.forEach(function (sg) { if (sg.t1 > t + .05) ends.push(sg.t1); });
    cuts.forEach(function (c) { if (c > t + .05) ends.push(c); });
    ends.sort(function (a, b) { return a - b; });
    var firstCut = cuts.filter(function (c) { return c > t + .05; })[0];
    var best = null;
    for (var i = 0; i < ends.length; i++) {
      var e = ends[i];
      if (e - t > MAXREEL) break;
      if (firstCut != null && e > firstCut + 1e-6) break;
      var P = pickPeriod(e - t + SLACK), R0 = new Reel(t, P);
      fillReel(R0, segs, ops, e);
      if (R0.over()) break;
      best = { e: e, R: R0 };
    }
    if (!best) {
      // split the current stretch by time until it fits
      var lo = .4, hi = Math.min(MAXREEL, (ends[0] || t + MAXREEL) - t);
      if (firstCut != null) hi = Math.min(hi, firstCut - t);
      for (var it = 0; it < 14; it++) {
        var mid = (lo + hi) / 2, Pm = pickPeriod(mid + SLACK), Rm = new Reel(t, Pm);
        fillReel(Rm, segs, ops, t + mid);
        if (Rm.over()) hi = mid; else { lo = mid; best = { e: t + mid, R: Rm }; }
      }
      if (!best) { var Pq = pickPeriod(.4 + SLACK), Rq = new Reel(t, Pq); fillReel(Rq, segs, ops, t + .4); best = { e: t + .4, R: Rq }; }
    }
    reels.push(best.R.out());
    t = best.e;
  }
  return { reels: reels, end: t };
}

function finalReel(t, w) {
  var R0 = new Reel(t, 18);
  var seg = { ty: 'idle', x: w.x, face: w.face, dark: w.dark, t0: t, t1: t + 1e9, w0: w };
  fillReel(R0, [seg], [], t + 18);
  return R0.out();
}

// ---------------------------------------------------------------- taps
function react(sim, tap, st) {
  var w = sim.w;
  if (tap.spot < 0) {          // the bulb
    if (!w.dark) {
      sim.op(sim.t, { op: 'dark', on: true }); applyOp(w, { op: 'dark', on: true });
      if (!w.away) { sim.clip('scared'); sim.walkTo(BX, 'walk_dark'); sim.clip('reach_dark'); }
    } else {
      sim.op(sim.t, { op: 'dark', on: false }); applyOp(w, { op: 'dark', on: false });
      if (!w.away) sim.clip('blinded');
    }
    sim.flush();
    return;
  }
  if (w.away || w.dark) return;
  var cw = W / COLS, cx = (tap.spot + .5) * cw;
  if (Math.abs(cx - w.x) < cw * .85) {
    var dt = Math.max(0, tap.t - (st.tkT || 0));
    st.tk = Math.max(0, (st.tk || 0) - .42 * dt) + .45; st.tkT = tap.t;
    w.face = cx >= w.x ? 1 : -1;
    if (st.tk >= 2.35) { sim.clip('fume'); st.tk = .6; }
    else if (st.tk >= 1.35) { sim.clip('dizzy'); if (st.tk > 1.6 && sim.rng() < .6) { sim.clip('miffed'); if (sim.rng() < .4) sim.say(sim.pick(['Hey!', 'Rude.', 'I was busy.']), 1.8); } }
    else { var pv = sim.rng(); sim.clip(pv < .3 && MAN.clips.poke2 ? 'poke2' : (pv < .55 && MAN.clips.poke3 ? 'poke3' : 'poke')); }
    sim.flush();
    return;
  }
  var near = null;
  w.items.forEach(function (it) { if (Math.abs(it.x - cx) < cw * .7 && (!near || Math.abs(it.x - cx) < Math.abs(near.x - cx))) near = it; });
  if (near) { sim.tidy(near, true); sim.flush(); return; }
  var d = cx >= w.x ? 1 : -1, stand = clamp(cx - d * S * .42, XMIN, XMAX);
  if (Math.abs(stand - w.x) > S * .2) sim.walkTo(stand);
  w.face = d;
  sim.clip('sniff');
  sim.flush();
}

// ---------------------------------------------------------------- entry point
function plan(input) {
  var inp = typeof input === 'string' ? JSON.parse(input) : input;
  var now = inp.now, st = inp.state || null, taps = (inp.taps || []).slice().sort(function (a, b) { return a.t - b.t; });
  if (!st || !st.segs || st.v !== 4) st = { v: 4, seed: (Math.floor(now) % 100000) + 7, segs: [], ops: [], endWorld: newWorld(), tk: 0, tkT: 0 };
  st.seed = (st.seed + 1) % 2147483647;
  var rng = rngFrom(st.seed * 2654435761);
  var start = now, w;
  var keepSegs = [], keepOps = [];
  var cur = worldAt(st, now);
  if (taps.length) {
    // the reaction starts now: drop what was planned after this moment
    w = cur.w;
    var sim = new Sim(start, w, rng, inp.tz || 0);
    taps.forEach(function (tp) { react(sim, tp, st); });
    if (!sim.segs.length) sim.idle(.8);
    keepSegs = sim.segs; keepOps = sim.ops;
    w = sim.w; start = sim.t;
  } else if (cur.seg) {
    // keep the plan from the segment we are in
    st.segs.forEach(function (sg) { if (sg.t1 > now) keepSegs.push(sg); });
    st.ops.forEach(function (o) { if (o.t >= keepSegs[0].t0 - 1e-6) keepOps.push(o); });
    w = clone(st.endWorld); start = keepSegs[keepSegs.length - 1].t1;
  } else {
    w = cur.w; start = now;
  }
  var sim2 = new Sim(start, w, rng, inp.tz || 0);
  if (w.away && !keepSegs.length) { sim2.seg({ ty: 'away', t0: sim2.t, t1: sim2.t + .5 }); }
  var guard = 0;
  while (sim2.t < now + HORIZON && guard++ < 200) sim2.step();
  // end on a calm moment in the room
  guard = 0;
  while ((sim2.w.away || sim2.w.dark || sim2.w.pocket) && guard++ < 10) sim2.step();
  sim2.flush();
  sim2.idle(2);
  var segs = keepSegs.concat(sim2.segs), ops = keepOps.concat(sim2.ops);
  ops.forEach(function (o) { delete o.done; });
  var endT = sim2.t;
  var br = buildReels(segs, ops, now, endT - 2);
  var entries = br.reels;
  entries.push(finalReel(br.end, sim2.w));
  st.segs = segs.filter(function (sg) { return sg.t1 > now - 1; });
  st.ops = ops.filter(function (o) { return o.t > now - 60; });
  st.endWorld = clone(sim2.w);
  st.end = endT;
  return JSON.stringify({ entries: entries, state: st });
}

if (typeof module !== 'undefined') module.exports = { setManifest: setManifest, plan: plan };
