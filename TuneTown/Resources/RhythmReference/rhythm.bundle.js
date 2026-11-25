(() => {
  // TuneTown/Resources/RhythmReference/native-switch.mjs
  var isSwitchHold = (n) => n.kind === "switch-hold" || n.kind === "switch-hold-swipe";
  var clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
  var add = (a, b) => [a[0] + b[0], a[1] + b[1]];
  var sub = (a, b) => [a[0] - b[0], a[1] - b[1]];
  var mul = (a, s) => [a[0] * s, a[1] * s];
  var dot = (a, b) => a[0] * b[0] + a[1] * b[1];
  var cross = (a, b) => a[0] * b[1] - a[1] * b[0];
  var len = (a) => Math.hypot(...a);
  var norm = (a) => len(a) > 1e-10 ? mul(a, 1 / len(a)) : [0, 1];
  var mix = (a, b, t) => add(a, mul(sub(b, a), t));
  function intersection(p, d, q2, e) {
    const c = cross(d, e);
    return Math.abs(c) < 1e-8 ? mix(p, q2, 0.5) : add(p, mul(d, cross(sub(q2, p), e) / c));
  }
  function cornerData(a, p, b, width) {
    const incoming = norm(sub(p, a)), outgoing = norm(sub(b, p)), turn = cross(incoming, outgoing);
    const curvesAway = turn > 0, sign = curvesAway ? 1 : -1, n0 = mul([incoming[1], -incoming[0]], sign), n1 = mul([outgoing[1], -outgoing[0]], sign), s = width * 0.5;
    const inset = s * Math.abs(cross(incoming, outgoing));
    const before = sub(p, mul(incoming, inset)), after = add(p, mul(outgoing, inset));
    const innerStart = sub(before, mul(n0, s)), innerEnd = sub(after, mul(n1, s));
    const outerStart = add(before, mul(n0, s)), outerEnd = add(after, mul(n1, s));
    const i = intersection(innerStart, incoming, innerEnd, outgoing), o = intersection(outerStart, incoming, outerEnd, outgoing);
    const innerHalf = len(sub(innerStart, i)) * 0.5, outerHalf = len(sub(outerStart, o)) * 0.5;
    const is = add(innerStart, mul(incoming, innerHalf)), ie = sub(innerEnd, mul(outgoing, innerHalf));
    const os = add(outerStart, mul(incoming, outerHalf)), oe = sub(outerEnd, mul(outgoing, outerHalf));
    return { incoming, outgoing, n0, n1, curvesAway, turn, innerStart: is, innerEnd: ie, outerStart: os, outerEnd: oe, innerHalf, outerHalf, center: p };
  }
  function refineCorner(c, previous, next, width) {
    if (Math.abs(c.turn) < 1e-7) return null;
    const { incoming, outgoing, n0, n1 } = c, ratio = (n, d) => d === 0 ? 0 : n / d;
    const innerBefore = ratio(c.innerHalf, previous.outerHalf + c.innerHalf) * dot(sub(previous.outerEnd, c.innerStart), incoming);
    const innerAfter = -ratio(c.innerHalf, c.innerHalf + next.outerHalf) * dot(sub(next.outerStart, c.innerEnd), outgoing);
    const outerBefore = ratio(c.outerHalf, previous.innerHalf + c.outerHalf) * dot(sub(previous.innerEnd, c.outerStart), incoming);
    const outerAfter = -ratio(c.outerHalf, c.outerHalf + next.innerHalf) * dot(sub(next.innerStart, c.outerEnd), outgoing);
    const innerTrim = clamp(Math.max(innerBefore, innerAfter), 0, c.innerHalf), outerTrim = clamp(Math.max(outerBefore, outerAfter), 0, c.outerHalf);
    const is = add(c.innerStart, mul(incoming, innerTrim)), ie = sub(c.innerEnd, mul(outgoing, innerTrim));
    const os = add(c.outerStart, mul(incoming, outerTrim)), oe = sub(c.outerEnd, mul(outgoing, outerTrim));
    const ic = intersection(is, mul(n0, -1), ie, mul(n1, -1)), oc = intersection(os, mul(n0, -1), oe, mul(n1, -1));
    const ir = len(sub(is, ic)), or = len(sub(os, oc));
    const sample = (t) => {
      const n = norm(mix(n0, n1, t)), ip = add(ic, mul(n, ir)), op = add(oc, mul(n, or)), across = norm(sub(op, ip)), sign = c.curvesAway ? 1 : -1;
      return { pos: mix(ip, op, 0.5), widthMultiplier: len(sub(op, ip)) / width, tangent: [-across[1] * sign, across[0] * sign], splineTangent: norm(mix(incoming, outgoing, t)) };
    };
    const start = sample(0), end = sample(1);
    if (![...start.pos, ...end.pos].every(Number.isFinite) || end.pos[1] <= start.pos[1]) return null;
    return { start, end, sample, center: c.center, innerTrim, outerTrim };
  }
  function buildSwitchPath(note, { worldSpeed = 1, laneWidth = 1, tileWidth = laneWidth * 0.9 } = {}) {
    const source = note.points?.length ? note.points : [{ time: note.time, lane: note.lane }, { time: note.end, lane: note.endLane ?? note.lane }];
    const points = source.map((p) => ({ time: p.time, pos: [(p.lane - note.lane) * laneWidth, (p.time - note.time) * worldSpeed] }));
    const cornerPoints = points.map((p, i) => cornerData(points[Math.max(0, i - 1)].pos, p.pos, points[Math.min(points.length - 1, i + 1)].pos, tileWidth));
    const corners = cornerPoints.map((c, i) => i && i < points.length - 1 ? refineCorner(c, cornerPoints[i - 1], cornerPoints[i + 1], tileWidth) : null), sections = [];
    let cursor = points[0].pos;
    const linear = (a, b) => {
      if (b[1] > a[1] + 1e-9) sections.push({ startTime: note.time + a[1] / worldSpeed, endTime: note.time + b[1] / worldSpeed, sample: (t) => ({ pos: mix(a, b, t), tangent: norm(sub(b, a)), widthMultiplier: 1 }) });
    };
    for (let i = 1; i < points.length; i++) {
      const c = corners[i];
      if (c) {
        linear(cursor, c.start.pos);
        sections.push({ startTime: note.time + c.start.pos[1] / worldSpeed, endTime: note.time + c.end.pos[1] / worldSpeed, sample: c.sample });
        cursor = c.end.pos;
      } else {
        linear(cursor, points[i].pos);
        cursor = points[i].pos;
      }
    }
    const path = { note, laneWidth, tileWidth, worldSpeed, points, corners, sections, arc: [], length: 0 };
    let prev;
    for (const s of sections) for (let i = 0; i <= 96; i++) {
      const t = s.startTime + (s.endTime - s.startTime) * i / 96, p = s.sample(i / 96).pos;
      if (prev) path.length += len(sub(p, prev));
      path.arc.push({ time: t, pos: p, distance: path.length });
      prev = p;
    }
    return path;
  }
  function sampleSwitchPath(path, time) {
    const sections = path.sections;
    if (!sections.length) return { pos: [0, 0], lane: path.note.lane, tangent: [0, 1], widthMultiplier: 1, time };
    const section = sections.find((s) => time <= s.endTime) || sections.at(-1), t = clamp((time - section.startTime) / (section.endTime - section.startTime));
    const p = section.sample(t);
    return { ...p, lane: path.note.lane + p.pos[0] / path.laneWidth, time };
  }

  // TuneTown/Resources/RhythmReference/native-hud-state.mjs
  var clamp2 = (v) => Math.max(0, Math.min(1, v));
  var outQuad = (t) => 1 - (1 - clamp2(t)) ** 2;
  var SCORE_TYPES = { "PERFECT+": 6, PERFECT: 2, GREAT: 3, BAD: 4, MISS: 1 };
  var Tween = class {
    constructor() {
      this.active = false;
    }
    start(duration) {
      this.duration = duration;
      this.elapsed = 0;
      this.active = true;
    }
    stop() {
      this.active = false;
    }
    tick(dt) {
      if (!this.active) return null;
      this.elapsed += dt;
      const value = outQuad(this.duration > 0 ? this.elapsed / this.duration : 1);
      if (this.elapsed >= this.duration) this.active = false;
      return value;
    }
  };
  function channel(alpha = 0, visible = false) {
    return { alpha, visible, fadeIn: new Tween(), fadeOut: new Tween() };
  }
  var rgba = (c) => [c.r, c.g, c.b, c.a];
  var hexColor = (value) => {
    const hex3 = (value ?? "#FFFFFF").replace("#", "");
    return [0, 2, 4].map((i) => parseInt(hex3.slice(i, i + 2), 16) / 255).concat(1);
  };
  var NativeHUDState = class {
    constructor(manifest) {
      this.manifest = manifest;
      this.reset();
    }
    reset() {
      this.frame = 0;
      this.pendingScore = this.pendingMiss = null;
      this.queuedFrame = 0;
      this.current = null;
      this.lastTime = -Infinity;
      this.bestStart = -Infinity;
      this.master = channel(1, true);
      this.feedback = channel();
      this.streak = channel();
      this.feedbackTimer = this.streakTimer = -Infinity;
      this.feedbackPulse = new Tween();
      this.streakPulse = new Tween();
      this.prefabs = /* @__PURE__ */ new Map();
      this.streakScale = 1;
      this.streakText = "";
      this.streakColor = void 0;
      this.streakAmount = 0;
    }
    _show(channel2, duration, force = false) {
      channel2.fadeOut.stop();
      if ((!channel2.visible || force) && !channel2.fadeIn.active) {
        channel2.visible = true;
        channel2.fadeIn.start(duration);
      }
    }
    _hide(channel2, duration) {
      channel2.fadeIn.stop();
      if (channel2.visible && !channel2.fadeOut.active) {
        channel2.visible = false;
        channel2.fadeOut.start(duration);
      }
    }
    show() {
      this._show(this.master, this.manifest.settings.masterFadeInTime);
    }
    hide() {
      this._hide(this.master, this.manifest.settings.masterFadeOutTime);
      this.feedbackTimer = this.streakTimer = 0;
    }
    // Native UpdateStreak/ReduceStreak are immediate; only judgment selection is
    // queued. Explicit streakAction preserves the caller's scoring-event policy.
    updateStreak(event) {
      const s = this.manifest.settings, action = event.streakAction ?? (event.combo > 0 ? "update" : "clear");
      if (action === "none") return;
      if (action === "clear") {
        this._hide(this.streak, s.textFadeInTime);
        this.streakAmount = event.combo ?? 0;
        return;
      }
      if (action === "reduce") {
        this._show(this.streak, s.textFadeInTime);
        this.streakText = "STREAK LOST";
        this.streakColor = rgba(s.colorForMissStreak);
        this.streakPulse.start(s.textPulseTime);
        if (this.master.visible) this.streakTimer = s.missStreakNonActivityHideTime;
      } else {
        if (event.hasStreakData === false) this._hide(this.streak, s.textFadeInTime);
        else {
          this._show(this.streak, s.textFadeInTime);
          this.streakText = event.showStreak && event.combo > 0 ? `${event.combo} STREAK` : "";
          this.streakColor = event.streakColor;
          this.streakPulse.start(s.textPulseTime);
        }
        if (this.master.visible) this.streakTimer = s.streakNonActivityHideTime;
      }
      this.streakAmount = event.combo ?? this.streakAmount;
    }
    queue(event) {
      if (event.streakAction !== "none" && (event.combo !== void 0 || event.streakAction)) this.updateStreak(event);
      if (event.result === "MISS") {
        if (!this.pendingMiss && !this.pendingScore) this.queuedFrame = this.frame + 1;
        this.pendingMiss = event;
      } else {
        if (!this.pendingScore) this.queuedFrame = this.frame + 1;
        this.pendingScore = event;
      }
    }
    _tickChannel(channel2, dt) {
      const down = channel2.fadeOut.tick(dt), up = channel2.fadeIn.tick(dt);
      if (down !== null) channel2.alpha = 1 - down;
      if (up !== null) channel2.alpha = up;
    }
    _select(event, time) {
      const s = this.manifest.settings, key = event.translationKey ?? event.text ?? event.result, changed = this.current?.key !== key;
      if (!this.prefabs.has(key)) this.prefabs.set(key, { alpha: 1, scale: 1 });
      this.current = { ...event, key };
      this.feedback.alpha = this.prefabs.get(key).alpha;
      this._show(this.feedback, s.textFadeInTime, changed);
      this.feedbackPulse.start(s.textPulseTime);
      if (this.master.visible) this.feedbackTimer = s.feedbackNonActivityHideTime;
      if (event.result !== "MISS" && event.feedbackAnimations !== false && s.scoresTypeForBestAnimation.includes(SCORE_TYPES[event.result])) this.bestStart = time;
    }
    update(time) {
      if (time < this.lastTime) this.reset();
      const dt = Number.isFinite(this.lastTime) ? Math.max(0, time - this.lastTime) : 0;
      this.lastTime = time;
      this.frame++;
      const s = this.manifest.settings;
      this._tickChannel(this.master, dt);
      this._tickChannel(this.feedback, dt);
      this._tickChannel(this.streak, dt);
      const pulse = this.feedbackPulse.tick(dt), streakPulse = this.streakPulse.tick(dt);
      if (this.current) {
        const p = this.prefabs.get(this.current.key);
        p.alpha = this.feedback.alpha;
        if (pulse !== null) p.scale = 1 + (s.pulseScale - 1) * (1 - pulse);
      }
      if (streakPulse !== null) this.streakScale = 1 + (s.pulseScale - 1) * (1 - streakPulse);
      if (this.feedbackTimer >= 0) {
        this.feedbackTimer -= dt;
        if (this.feedbackTimer < 0) this._hide(this.feedback, s.textFadeInTime);
      }
      if (this.streakTimer >= 0) {
        this.streakTimer -= dt;
        if (this.streakTimer < 0) this._hide(this.streak, s.textFadeInTime);
      }
      if ((this.pendingScore || this.pendingMiss) && this.frame > this.queuedFrame) {
        const event = this.pendingScore ?? this.pendingMiss;
        if (this.pendingScore) this.pendingScore = null;
        else this.pendingMiss = null;
        this._select(event, time);
      }
      const result = this.current?.result, type = SCORE_TYPES[result], prefab = this.current ? this.prefabs.get(this.current.key) : null;
      return {
        text: this.current?.text ?? result ?? "",
        bonus: this.current?.bonus ?? type === 6,
        characterSpacing: this.current?.characterSpacing,
        streakText: this.streakText,
        color: this.manifest.scoreColors[type]?.text ?? [1, 1, 1, 1],
        streakColor: this.streakColor,
        graphicsColor: result === "MISS" ? hexColor(this.manifest.feedbackWrongLaneColor) : this.manifest.scoreColors[type]?.text ?? [1, 1, 1, 1],
        alpha: prefab?.alpha ?? 0,
        masterAlpha: this.master.alpha,
        bestAlpha: this.master.alpha,
        streakAlpha: this.streak.alpha,
        scale: prefab?.scale ?? 1,
        streakScale: this.streakScale,
        bestAge: time - this.bestStart
      };
    }
  };

  // TuneTown/Resources/RhythmReference/native-engine.mjs
  function stepValue(points, beat, fallback = 1) {
    for (let i = (points?.length || 0) - 1; i >= 0; i--) if (points[i].beat <= beat) return points[i].value;
    return fallback;
  }
  var isHold = (note) => ["hold", "hold-swipe", "switch-hold", "switch-hold-swipe"].includes(note.kind);
  var hasTailSwipe = (note) => note.kind.endsWith("-swipe");
  var flickVectors = { 1: [0, -1], 2: [0, 1], 3: [-1, 0], 4: [1, 0], 5: [-Math.SQRT1_2, -Math.SQRT1_2], 6: [Math.SQRT1_2, -Math.SQRT1_2], 7: [Math.SQRT1_2, Math.SQRT1_2], 8: [-Math.SQRT1_2, Math.SQRT1_2] };

  // TuneTown/Resources/RhythmReference/native-track.mjs
  var clamp3 = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
  function curveValue(keys, time, component4) {
    const val = (key, prop) => component4 ? key[prop]?.[component4] : key[prop];
    if (time <= keys[0].time) return val(keys[0], "value");
    if (time >= keys.at(-1).time) return val(keys.at(-1), "value");
    const i = keys.findIndex((k) => k.time > time), a = keys[i - 1], b = keys[i], dt = b.time - a.time, t = (time - a.time) / dt;
    const m0 = val(a, "outSlope"), m1 = val(b, "inSlope"), v0 = val(a, "value"), v1 = val(b, "value");
    if (m0 === null || m1 === null) return v0;
    return (2 * t ** 3 - 3 * t * t + 1) * v0 + (t ** 3 - 2 * t * t + t) * dt * m0 + (-2 * t ** 3 + 3 * t * t) * v1 + (t ** 3 - t * t) * dt * m1;
  }
  var NativeTrack = class {
    constructor(config, camera, width, height, laneCount = 3) {
      if (!Number.isInteger(laneCount) || laneCount < 1 || laneCount > 8) throw new RangeError("Unsupported lane count");
      this.laneCount = laneCount;
      this.centerLane = (laneCount - 1) / 2;
      this.config = config;
      this.camera = camera;
      this.width = width;
      this.height = height;
      this.tan = Math.tan(camera.fieldOfView * Math.PI / 360);
      this.aspect = width / height;
      const bottomWidth = config.endWidth + config.endYFromBottom * (config.endWidth - config.startWidth) / (config.startYFromBottom - config.endYFromBottom);
      const bottomDepth = 10 / bottomWidth, startDepth = 10 / config.startWidth;
      const bottomY = -bottomDepth * this.tan, startY = (2 * config.startYFromBottom - 1) * startDepth * this.tan;
      this.fullWidth = 20 * this.tan * this.aspect;
      this.laneWidth = this.fullWidth / laneCount;
      const keys = config.curve, maxTime = keys.at(-1).time, maxValue = Math.max(...keys.map((k) => k.value));
      this.points = [];
      this.length = 0;
      for (let i = config.divisions - 1; i >= 0; i--) {
        const t = maxTime * i / (config.divisions - 1), p = { x: 0, y: bottomY + (startY - bottomY) * curveValue(keys, t) / maxValue, z: bottomDepth + (startDepth - bottomDepth) * t / maxTime - 10 };
        if (this.points.length) {
          const a = this.points.at(-1);
          this.length += Math.hypot(p.y - a.y, p.z - a.z);
        }
        p.distance = this.length;
        this.points.push(p);
      }
      const target = height * (1 - config.perfectYFromBottom);
      for (let i = 1; i < this.points.length; i++) {
        const a = this.points[i - 1], b = this.points[i], ay = this.project(a).y, by = this.project(b).y;
        if (ay <= target && target <= by) this.perfectProgress = (a.distance + (b.distance - a.distance) * (target - ay) / (by - ay)) / this.length;
      }
      const n = camera.near, f5 = camera.far, q2 = 1 / this.tan;
      this.view = new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, -1, 0, 0, 0, -10, 1]);
      this.vp = new Float32Array([q2 / this.aspect, 0, 0, 0, 0, q2, 0, 0, 0, 0, (f5 + n) / (f5 - n), 1, 0, 0, 10 * (f5 + n) / (f5 - n) - 2 * f5 * n / (f5 - n), 10]);
    }
    sample(progress2) {
      const distance = progress2 * this.length;
      let i = this.points.findIndex((p) => p.distance >= distance);
      if (i === 0) i = 1;
      else if (i < 0) i = this.points.length - 1;
      const a = this.points[i - 1], b = this.points[i], l = b.distance - a.distance, t = (distance - a.distance) / l, dy = (b.y - a.y) / l, dz = (b.z - a.z) / l;
      return { x: 0, y: a.y + (b.y - a.y) * t, z: a.z + (b.z - a.z) * t, dy, dz, ny: -dz, nz: dy, progress: progress2 };
    }
    progress(songTime, noteTime, travelModifier = 1, speed = this.config.timeToPerfect) {
      return this.perfectProgress + (songTime - noteTime) * this.perfectProgress / (speed * travelModifier);
    }
    project(p) {
      const d = p.z + 10;
      return { x: this.width / 2 + p.x / d / this.tan / this.aspect * this.width / 2, y: this.height / 2 - p.y / d / this.tan * this.height / 2, depth: d };
    }
    unproject(x, y) {
      let a = 0, b = 1;
      for (let i = 0; i < 30; i++) {
        const m = (a + b) / 2;
        if (this.screen(m).y < y) a = m;
        else b = m;
      }
      const p = this.sample((a + b) / 2), depth = p.z + 10;
      return { x: (x - this.width / 2) * depth * this.tan * this.aspect / (this.width / 2), progress: (a + b) / 2 };
    }
    point(progress2, lane = this.centerLane, across = 0, up = 0) {
      const p = this.sample(progress2);
      return { ...p, x: (lane - this.centerLane) * this.laneWidth + across, y: p.y + p.ny * up, z: p.z + p.nz * up };
    }
    screen(progress2, lane = this.centerLane) {
      const p = this.point(progress2, lane), s = this.project(p);
      return { ...s, width: this.fullWidth / (p.z + 10) / this.tan / this.aspect * this.width / 2 };
    }
    fade(progress2) {
      return clamp3((progress2 - this.config.fadeEndProgress) / (this.config.fadeStartProgress - this.config.fadeEndProgress));
    }
    fadeUniform() {
      const a = this.sample(this.config.fadeStartProgress), b = this.sample(this.config.fadeEndProgress);
      return [a.y, a.z, b.y - a.y, b.z - a.z];
    }
  };
  function buildNoteLayout(notes, track2, speed, spacingFraction, travelValue) {
    const rows = notes.map((n) => {
      const rate = track2.perfectProgress / (speed * travelValue(n.beat)), worldRate = rate * track2.length;
      const half = track2.laneWidth * track2.config.interactionVisualAreaHeightToWidthRatio / worldRate / 2;
      return { note: n, rate, worldRate, defaultHeight: half * 2 * worldRate, start: n.time - half, end: n.end + (["hold", "switch-hold"].includes(n.kind) ? 0 : half) };
    }).sort((a, b) => a.note.time - b.note.time || (a.note.sourceOrder ?? a.note.id) - (b.note.sourceOrder ?? b.note.id));
    const previous = /* @__PURE__ */ new Map();
    for (const row of rows) {
      const a = previous.get(row.note.lane);
      if (a && row.start < a.end) a.after = row.before = (row.start + a.end) / 2;
      previous.set(row.note.lane, row);
    }
    for (let i = 0; i < rows.length; ) {
      let j = i + 1;
      while (j < rows.length && rows[j].note.beat === rows[i].note.beat) j++;
      const group = rows.slice(i, j), start = Math.max(...group.map((r) => Math.max(r.start, r.before ?? -Infinity))), end = Math.min(...group.map((r) => Math.min(r.end, r.after ?? Infinity)));
      for (const r of group) {
        const half = Math.min(r.note.time - start, end - r.note.time) - track2.laneWidth * spacingFraction * 0.5 / r.worldRate;
        r.boundStart = r.note.time - half;
        r.boundEnd = r.note.end === r.note.time ? r.note.time + half : Math.min(r.end, r.after ?? Infinity);
      }
      i = j;
    }
    const copy = (to, from) => {
      to.boundStart = to.note.time - (from.note.time - from.boundStart);
      to.boundEnd = to.note.time + (from.boundEnd - from.note.end);
    };
    for (let i = 1; i < rows.length; i++) if (rows[i].note.copySize === 1) copy(rows[i], rows[i - 1]);
    for (let i = rows.length - 2; i >= 0; i--) if (rows[i].note.copySize === 2) copy(rows[i], rows[i + 1]);
    return new Map(rows.map((r) => [r.note.id, { ...r, start: Math.max(r.start, r.boundStart), end: Math.min(r.end, r.boundEnd) }]));
  }

  // TuneTown/Resources/RhythmReference/webgl-assets.mjs
  var assetURL = (url) => globalThis.TuneTownAssets?.resolve(url) || url;
  var identityMatrix = () => new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  async function loadProgram(gl, vertex, fragment) {
    const source = await Promise.all([vertex, fragment].map((url) => fetch(url).then((r) => {
      if (!r.ok) throw new Error("Shader asset unavailable: " + url);
      return r.text();
    })));
    const program = gl.createProgram();
    for (const [i, type] of [[0, gl.VERTEX_SHADER], [1, gl.FRAGMENT_SHADER]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source[i].replaceAll("gl_FragData[0]", "gl_FragColor"));
      gl.compileShader(shader);
      if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
    return program;
  }
  async function loadTextures(gl, definitions) {
    const result = /* @__PURE__ */ new Map();
    await Promise.all(Object.entries(definitions).map(async ([key, definition]) => {
      const image = new Image();
      image.src = assetURL(definition.url);
      await image.decode();
      const texture = gl.createTexture();
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      const wrap = (value) => value === 0 ? gl.REPEAT : value === 2 ? gl.MIRRORED_REPEAT : gl.CLAMP_TO_EDGE, filter = definition.filterMode === 0 ? gl.NEAREST : gl.LINEAR;
      for (const [p, v] of [[gl.TEXTURE_MIN_FILTER, filter], [gl.TEXTURE_MAG_FILTER, filter], [gl.TEXTURE_WRAP_S, wrap(definition.wrapU)], [gl.TEXTURE_WRAP_T, wrap(definition.wrapV)]]) gl.texParameteri(gl.TEXTURE_2D, p, v);
      result.set(key, texture);
    }));
    return result;
  }
  function uniformLocations(gl, program) {
    const values = /* @__PURE__ */ new Map();
    return (name) => {
      if (!values.has(name)) values.set(name, gl.getUniformLocation(program, name));
      return values.get(name);
    };
  }
  function uploadAttributes(gl, program, buffers, attributes) {
    for (const [i, [name, size, data]] of attributes.entries()) {
      const location = gl.getAttribLocation(program, name);
      if (location < 0) continue;
      if (!buffers[i]) buffers[i] = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, buffers[i]);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(data), gl.DYNAMIC_DRAW);
      gl.enableVertexAttribArray(location);
      gl.vertexAttribPointer(location, size, gl.FLOAT, false, 0, 0);
    }
  }

  // TuneTown/Resources/RhythmReference/original-text.mjs
  var OriginalTargetText = class {
    constructor(gl) {
      this.gl = gl;
    }
    async load() {
      const gl = this.gl;
      this.font = await (await fetch("assets/visuals/perfect-text.json")).json();
      const [vs, fs] = await Promise.all(["vert", "frag"].map((ext) => fetch("assets/visuals/shaders/text." + ext).then((r) => r.text())));
      this.program = gl.createProgram();
      for (const [type, source] of [[gl.VERTEX_SHADER, vs], [gl.FRAGMENT_SHADER, fs.replace("gl_FragData[0]", "gl_FragColor")]]) {
        const shader = gl.createShader(type);
        gl.shaderSource(shader, source);
        gl.compileShader(shader);
        if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
        gl.attachShader(this.program, shader);
      }
      gl.linkProgram(this.program);
      if (!gl.getProgramParameter(this.program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.program));
      gl.useProgram(this.program);
      this.u = (name) => gl.getUniformLocation(this.program, name);
      for (const [name, value] of Object.entries(this.font.materialFloats)) gl.uniform1f(this.u(name), value);
      for (const [name, value] of Object.entries(this.font.materialColors)) gl.uniform4f(this.u(name), value.r, value.g, value.b, value.a);
      const identity8 = new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
      for (const matrix of ["unity_ObjectToWorld", "unity_WorldToObject", "_EnvMatrix"]) gl.uniform4fv(this.u("hlslcc_mtx4x4" + matrix + "[0]"), identity8);
      gl.uniform4f(this.u("_FaceTex_ST"), 1, 1, 0, 0);
      gl.uniform4f(this.u("_OutlineTex_ST"), 1, 1, 0, 0);
      gl.uniform1i(this.u("_MainTex"), 7);
      gl.uniform1i(this.u("_FaceTex"), 4);
      gl.uniform1i(this.u("_OutlineTex"), 4);
      this.buffers = Array.from({ length: 5 }, () => gl.createBuffer());
      const image = new Image();
      image.src = assetURL(this.font.atlas);
      await image.decode();
      gl.activeTexture(gl.TEXTURE7);
      gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      for (const [parameter, value] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, parameter, value);
    }
    draw(track2, color3 = [0.6117647, 0.6117647, 0.6117647, 1]) {
      const gl = this.gl, font = this.font;
      gl.useProgram(this.program);
      gl.uniform4fv(this.u("hlslcc_mtx4x4unity_MatrixVP[0]"), track2.vp);
      gl.uniform4fv(this.u("hlslcc_mtx4x4glstate_matrix_projection[0]"), track2.vp);
      gl.uniform4f(this.u("_ScreenParams"), gl.canvas.width, gl.canvas.height, 1 + 1 / gl.canvas.width, 1 + 1 / gl.canvas.height);
      gl.uniform3f(this.u("_WorldSpaceCameraPos"), 0, 0, -10);
      const ppu = 768 / track2.fullWidth, fontSize = font.fontSize * font.defaultPixelsPerUnit / ppu;
      const scale2 = fontSize / font.face.m_PointSize * 0.1, spacing = font.characterSpacing * fontSize * 1e-3;
      const glyphs = Array.from(font.text, (ch) => font.glyphs.find((g) => g.m_Index === font.characters.find((c) => c.m_Unicode === ch.codePointAt(0))?.m_GlyphIndex));
      const total = glyphs.reduce((n, g) => n + g.m_Metrics.m_HorizontalAdvance * scale2 + spacing, 0) - spacing;
      let cursor = -total / 2;
      const positions = [], normals = [], uvs = [], colors = [], extras = [], anchor = track2.sample(track2.perfectProgress);
      const baseline = -(font.face.m_AscentLine + font.face.m_DescentLine) / 2 * scale2, padding = font.padding;
      for (const glyph of glyphs) {
        const m = glyph.m_Metrics, r = glyph.m_GlyphRect;
        const left = cursor + (m.m_HorizontalBearingX - padding) * scale2, right = left + (m.m_Width + padding * 2) * scale2;
        const top = baseline + (m.m_HorizontalBearingY + padding) * scale2, bottom = top - (m.m_Height + padding * 2) * scale2;
        for (const [x, y, u, v] of [[left, bottom, 0, 0], [right, bottom, 1, 0], [left, top, 0, 1], [left, top, 0, 1], [right, bottom, 1, 0], [right, top, 1, 1]]) {
          positions.push(x, anchor.y - y * anchor.dy, anchor.z - y * anchor.dz);
          normals.push(0, anchor.ny, anchor.nz);
          colors.push(...color3);
          uvs.push((r.m_X - padding + u * (r.m_Width + padding * 2)) / font.atlasSize[0], (r.m_Y - padding + v * (r.m_Height + padding * 2)) / font.atlasSize[1], 0, scale2);
          extras.push(0, 0);
        }
        cursor += m.m_HorizontalAdvance * scale2 + spacing;
      }
      for (const [i, name, size, data] of [[0, "in_POSITION0", 3, positions], [1, "in_NORMAL0", 3, normals], [2, "in_COLOR0", 4, colors], [3, "in_TEXCOORD0", 4, uvs], [4, "in_TEXCOORD1", 2, extras]]) {
        const location = gl.getAttribLocation(this.program, name);
        if (location < 0) continue;
        gl.bindBuffer(gl.ARRAY_BUFFER, this.buffers[i]);
        gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(data), gl.DYNAMIC_DRAW);
        gl.enableVertexAttribArray(location);
        gl.vertexAttribPointer(location, size, gl.FLOAT, false, 0, 0);
      }
      gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
      gl.drawArrays(gl.TRIANGLES, 0, positions.length / 3);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    }
  };

  // TuneTown/Resources/RhythmReference/native-switch-overlap.mjs
  var f = Math.fround;
  var SWITCH_DEPTH = Object.freeze({ baseDefault: f(0.1), baseTop: 0.5, inner: 1, rim: 1, offsetStart: f(0.4), topTolerance: f(1e-3) });
  var FLOAT_MIN_DENORMAL = 1401298464324817e-60;
  function switchBeatsApproximately(a, b, epsilon = FLOAT_MIN_DENORMAL) {
    a = f(a);
    b = f(b);
    return Math.abs(f(b - a)) < Math.max(f(f(1e-6) * Math.max(Math.abs(a), Math.abs(b))), f(epsilon * 8));
  }
  function switchDepthOffset(beatProgress) {
    const t = f(beatProgress);
    if (t < 0) return SWITCH_DEPTH.offsetStart;
    if (t > 1) return 0;
    return f(f(-SWITCH_DEPTH.offsetStart * t) + SWITCH_DEPTH.offsetStart);
  }
  function pointBeat(point, bpm) {
    const beat = point.beat ?? (Number.isFinite(bpm) ? point.time * bpm / 60 : void 0);
    if (!Number.isFinite(beat)) throw new TypeError("Switch control points require beat values, or time and BPM.");
    return f(beat);
  }
  function interactionBeats(note, bpm) {
    const start = note.beat ?? (Number.isFinite(bpm) ? note.time * bpm / 60 : void 0);
    const end = note.endBeat ?? (Number.isFinite(bpm) ? note.end * bpm / 60 : start);
    if (!Number.isFinite(start) || !Number.isFinite(end)) throw new TypeError("Interactions require start/end beats, or time and BPM.");
    return { start: f(start), end: f(end) };
  }
  function classifySwitchOverlaps(notes, { bpm, nativeLastInteractionStartBeat, epsilon = FLOAT_MIN_DENORMAL } = {}) {
    const rows = notes.map((note, index) => ({ note, index, id: note.id ?? index, order: note.sourceOrder ?? index, ...interactionBeats(note, bpm) })).sort((a, b) => a.order - b.order || a.index - b.index);
    const lastStart = f(nativeLastInteractionStartBeat ?? rows.at(-1)?.start ?? 0), byId = /* @__PURE__ */ new Map(), pairs = [];
    for (const row of rows) {
      byId.set(row.id, { overlaps: false, beatProgress: 0, depthOffset: SWITCH_DEPTH.offsetStart });
      if (isSwitchHold(row.note)) {
        const points = row.note.points;
        if (!points?.length) throw new TypeError("Original switch control points are required for overlap classification.");
        row.points = points.map((p) => ({ beat: pointBeat(p, bpm), lane: p.lane }));
      }
    }
    for (let i = 0; i < rows.length; i++) {
      const a = rows[i];
      if (!a.points) continue;
      for (let j = i + 1; j < rows.length; j++) {
        const b = rows[j];
        if (a.end < b.start) break;
        if (!b.points) continue;
        let matched = false;
        for (let ai = 0; ai < a.points.length && !matched; ai++) {
          const ap = a.points[ai];
          for (let bi = 0; bi < b.points.length; bi++) {
            const bp = b.points[bi];
            if (switchBeatsApproximately(ap.beat, bp.beat, epsilon)) {
              if (b.points[bi + 1]?.lane === ap.lane || a.points[ai + 1]?.lane === bp.lane) {
                matched = true;
                break;
              }
            } else if (ap.beat < bp.beat) break;
          }
        }
        if (matched) {
          pairs.push([a.id, b.id]);
          for (const row of [a, b]) {
            const beatProgress = f(row.start / lastStart);
            byId.set(row.id, { overlaps: true, beatProgress, depthOffset: switchDepthOffset(beatProgress) });
          }
        }
      }
    }
    return { byId, pairs, nativeLastInteractionStartBeat: lastStart };
  }
  function materialRole(role) {
    if (role === "rim" || role.includes("Rim")) return "rim";
    if (role === "inner" || role === "DotMesh" || role.startsWith("Inner")) return "inner";
    if (role === "haze" || role.startsWith("Haze")) return "haze";
    if (role === "base" || role.startsWith("Base")) return "base";
    throw new RangeError(`Unknown source switch role ${role}`);
  }
  function switchMaterialForRole(role, { basic = false, overlaps = false } = {}) {
    const r = materialRole(role), depth = overlaps && (r === "base" || r === "rim");
    const nativeEnum = r === "base" ? depth ? 21 : 20 : r === "rim" ? depth ? 28 : 27 : r === "inner" ? 22 : 23;
    const material = r === "base" ? depth ? basic ? "21" : "20" : basic ? "19" : "18" : r === "rim" ? depth ? basic ? "29" : "28" : basic ? "27" : "26" : r === "inner" ? basic ? "25" : "24" : basic ? "23" : "22";
    return { material, shader: r === "haze" ? basic ? "716" : "710" : depth ? basic ? "709" : "719" : basic ? "690" : "704", nativeEnum };
  }
  function switchVertexDepth(role, vertex, mesh) {
    const r = materialRole(role);
    if (r === "inner") return SWITCH_DEPTH.inner;
    if (r === "rim") return SWITCH_DEPTH.rim;
    if (r === "haze") return 0;
    if (role === "BaseRepeatMesh") {
      if (!mesh?.bounds) throw new TypeError("Source bounds are required for the regular repeat top-depth test.");
      if (Math.abs(f(f(vertex[1]) - f(mesh.bounds.max[1]))) < SWITCH_DEPTH.topTolerance) return SWITCH_DEPTH.baseTop;
    }
    return SWITCH_DEPTH.baseDefault;
  }

  // TuneTown/Resources/RhythmReference/native-switch-gpu.mjs
  var f2 = Math.fround;
  var clamp4 = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
  var mix2 = (a, b, t) => a + (b - a) * t;
  var SWITCH_GPU_VECTOR_LIMIT = 256;
  var SWITCH_GPU_VECTORS_PER_SECTION = 3;
  var SWITCH_GPU_SECTIONS_PER_BATCH = Math.floor(SWITCH_GPU_VECTOR_LIMIT / SWITCH_GPU_VECTORS_PER_SECTION);
  var arcCache = /* @__PURE__ */ new WeakMap();
  var activePathCache = /* @__PURE__ */ new WeakMap();
  var geometryCache = /* @__PURE__ */ new WeakMap();
  var SWITCH_FLICK_INNER_END_OFFSET = -0.07000000029802322;
  function buildSwitchGPUActivePath(path, touchTime, startBufferDuration) {
    const old = activePathCache.get(path);
    if (old?.touchTime === touchTime && old?.startBufferDuration === startBufferDuration) return old.path;
    const note = path.note, source = note.points?.length ? note.points : [{ time: note.time, lane: note.lane }, { time: note.end, lane: note.endLane ?? note.lane }];
    const end = source.at(-1), references = [];
    let changesLane = true;
    for (const p of source.slice(0, -1)) if (p.time < end.time - 0.10000000149011612) {
      references.push({ ...p });
      changesLane = p.lane !== end.lane;
    }
    if (changesLane) references.push({ time: end.time - 0.10000000149011612, lane: end.lane, forced: true });
    references.push({ time: end.time - 0.05000000074505806, lane: end.lane, forced: true }, { ...end });
    const points = [];
    let firstTime = touchTime, firstLane = note.lane, lastTime = end.time, lastLane = end.lane, hasFirst = false, hasLast = false;
    for (let i = 0; i < references.length; i++) {
      const p = references[i], previous = references[i - 1], next = references[i + 1];
      const nextTime = next?.time ?? p.time;
      if (touchTime > nextTime) continue;
      if (touchTime <= p.time) {
        if (i === 0) {
          firstTime = p.time;
          firstLane = p.lane;
          hasFirst = true;
          if (next?.lane === p.lane && !p.forced) continue;
        } else if (i === references.length - 1) {
          lastTime = p.time;
          lastLane = p.lane;
          hasLast = true;
          if (previous?.lane === p.lane && !p.forced) continue;
        } else if (previous?.lane === p.lane && next?.lane === p.lane && !p.forced) continue;
        points.push({ time: p.time, lane: p.lane });
      } else {
        const t = clamp4((touchTime - p.time) / (nextTime - p.time || 1));
        firstTime = mix2(p.time, nextTime, t);
        firstLane = mix2(p.lane, next?.lane ?? p.lane, t);
        hasFirst = true;
        if ((next?.lane !== p.lane || p.forced) && Math.abs(nextTime - touchTime) >= Math.max(Math.abs(nextTime - note.time), Math.abs(touchTime - note.time)) * 1e-6) points.push({ time: firstTime, lane: firstLane });
      }
    }
    if (hasFirst) points.unshift({ time: firstTime - startBufferDuration, lane: firstLane });
    if (points.length > 3 && points[1].lane !== points[2].lane && points[2].lane !== points[3].lane) {
      const factor = clamp4(1 - Math.abs(points[2].time - points[1].time) / 0.05000000074505806);
      points[1] = { time: mix2(points[1].time, (points[0].time + points[2].time) * 0.5, factor), lane: mix2(points[1].lane, (points[0].lane + points[2].lane) * 0.5, factor) };
    }
    if (hasLast) points.push({ time: note.kind === "switch-hold-swipe" ? lastTime + startBufferDuration : Math.max(lastTime, touchTime + startBufferDuration), lane: lastLane });
    if (points.length < 2) {
      points.length = 0;
      points.push({ time: touchTime - startBufferDuration, lane: end.lane }, { time: touchTime + startBufferDuration, lane: end.lane });
    }
    const active = buildSwitchPath({ ...note, points }, { worldSpeed: path.worldSpeed, laneWidth: path.laneWidth, tileWidth: path.tileWidth });
    activePathCache.set(path, { touchTime, startBufferDuration, path: active });
    return active;
  }
  function writeSwitchSectionVectors(target, sectionIndex, start, end, tileWidth) {
    if (!Number.isInteger(sectionIndex) || sectionIndex < 0 || sectionIndex >= SWITCH_GPU_SECTIONS_PER_BATCH) throw new RangeError("Switch section exceeds the native 256-vector shader array.");
    const offset = sectionIndex * 12;
    if (target.length < offset + 12) throw new RangeError("Switch vector target is too small.");
    const angle = (p) => {
      const t = p.splineTangent ?? p.tangent;
      const a = f2(Math.acos(clamp4(t[0], -1, 1)));
      return t[1] <= 0 ? -a : a;
    };
    target.set([angle(start), angle(end), 0, 0], offset);
    for (const [i, p] of [start, end].entries()) {
      const width = f2(f2(tileWidth * 0.5) * f2(p.widthMultiplier ?? 1));
      const x = f2(f2(p.tangent[1]) * width), z = f2(-f2(p.tangent[0]) * width);
      target.set([f2(f2(p.pos[0]) - x), f2(f2(p.pos[1]) - z), f2(f2(p.pos[0]) + x), f2(f2(p.pos[1]) + z)], offset + 4 + i * 4);
    }
    return target;
  }
  function arcTable(path, sample) {
    let table = arcCache.get(path);
    if (table) return table;
    table = [];
    let distance = 0, previous;
    for (const section of path.sections) for (let i = 0; i <= 96; i++) {
      const time = mix2(section.startTime, section.endTime, i / 96), point = { ...section.sample(i / 96), time };
      if (previous) distance += Math.hypot(point.pos[0] - previous.pos[0], point.pos[1] - previous.pos[1]);
      table.push({ time, distance, point });
      previous = point;
    }
    if (!table.length) table.push({ time: path.note.time, distance: 0, point: { ...sample(path, path.note.time), time: path.note.time } });
    arcCache.set(path, table);
    return table;
  }
  function distanceAtTime(table, time) {
    const b = table.find((p) => p.time >= time) || table.at(-1), i = table.indexOf(b), a = table[Math.max(0, i - 1)];
    return mix2(a.distance, b.distance, a === b ? 0 : clamp4((time - a.time) / (b.time - a.time || 1)));
  }
  function atDistance(table, distance, path, sample) {
    const first = table[0], last = table.at(-1);
    if (distance < 0 || distance > last.distance) {
      const edge = distance < 0 ? first : last, p = edge.point, t = p.splineTangent ?? p.tangent, d = distance - edge.distance;
      const pos = [p.pos[0] + t[0] * d, p.pos[1] + t[1] * d];
      return { ...p, pos, time: path.note.time + pos[1] / path.worldSpeed };
    }
    const b = table.find((p) => p.distance >= distance) || last, i = table.indexOf(b), a = table[Math.max(0, i - 1)];
    const time = mix2(a.time, b.time, a === b ? 0 : (distance - a.distance) / (b.distance - a.distance || 1));
    return { ...sample(path, time), time };
  }
  var straightOffset = (p, d, path, widthMultiplier = 1) => {
    const t = p.splineTangent ?? p.tangent, pos = [p.pos[0] + t[0] * d, p.pos[1] + t[1] * d];
    return { ...p, pos, tangent: t, splineTangent: t, widthMultiplier, time: path.note.time + pos[1] / path.worldSpeed };
  };
  function switchGPUSectionWeights(path, { startTime = path.note.time, endTime = path.note.end, time = 0, travelSeconds = 2, budget = 41 } = {}) {
    const center = time + travelSeconds, halfWindow = f2(3 / path.worldSpeed), window2 = [center - halfWindow, center + halfWindow], sections = [];
    for (const [sourceIndex, source] of path.sections.entries()) {
      const start = Math.max(startTime, source.startTime), end = Math.min(endTime, source.endTime);
      if (end <= start) continue;
      const a = source.sample(0), b = source.sample(1), curve = Math.abs(a.tangent[0] * b.tangent[1] - a.tangent[1] * b.tangent[0]) > 1e-6;
      const intersects = source.startTime <= window2[1] && source.endTime >= window2[0];
      const length2 = source.length ?? Math.hypot(b.pos[0] - a.pos[0], b.pos[1] - a.pos[1]);
      const weight = source.startTime > window2[1] ? 1 : curve ? 7 : intersects ? f2(1 + f2(14 * clamp4(f2(length2 / 22.5)))) : 1;
      sections.push({ sourceIndex, startTime: start, endTime: end, curve, weight, count: 0 });
    }
    const total = sections.reduce((sum, s) => f2(sum + s.weight), 0);
    let assigned = 0, remaining = budget;
    for (let i = 0; i < sections.length; i++) {
      const section = sections[i];
      let count = Math.max(2, Math.trunc(f2(f2(section.weight / total) * budget)));
      assigned += count;
      if (i === sections.length - 1 && assigned < budget) count += budget - assigned;
      section.count = Math.max(0, Math.min(remaining, count));
      remaining -= section.count;
    }
    return { sections, budget, window: window2, remaining };
  }
  function switchGPUSectionPlan(manifest, path, sample, options = {}) {
    const { note = path.note, time = note.time, travelSeconds = 2, holding = false, touchTime, consumedTime, checkpoint = false, deluxe = false, haze = false, tileWidth = path.tileWidth, intermediateEndTime = note.intermediateEndTime ?? note.end } = options;
    const touch = clamp4(consumedTime ?? (holding ? touchTime ?? time : note.time), note.time, note.end);
    const defaultHeight = path.laneWidth * (options.track?.config?.interactionVisualAreaHeightToWidthRatio ?? 1);
    const startBufferDuration = options.startBufferDuration ?? note.startBufferDuration ?? f2(defaultHeight / path.worldSpeed) * 0.5;
    path = buildSwitchGPUActivePath(path, touch, startBufferDuration);
    const rules2 = manifest.nativeRules, defs = manifest.definitions, meshes = manifest.meshes;
    const raw = (role2) => meshes[defs[role2]?.mesh], regular = raw("BaseRepeatMesh");
    if (!regular || !path.sections.length) return { base: [], inner: [], haze: [], rim: [], weights: { sections: [] } };
    const referenceWidth = f2((regular.sourceBounds?.m_Extent?.z ?? (regular.bounds.max[2] - regular.bounds.min[2]) * 0.5) * 2), yScale = f2(tileWidth / referenceWidth);
    const vertexYOffset = f2(f2((regular.sourceBounds?.m_Extent?.y ?? (regular.bounds.max[1] - regular.bounds.min[1]) * 0.5) * 2) * yScale);
    const extent = (role2) => {
      const mesh = raw(role2);
      if (!mesh) return 0;
      const reference = role2.startsWith("Base") ? mesh : raw("BaseFrontMesh");
      const width = reference.bounds.max[2] - reference.bounds.min[2];
      return (mesh.bounds.max[0] - mesh.bounds.min[0]) * (defs[role2].uniformStretch ? tileWidth / width : 1);
    };
    const table = arcTable(path, sample), endDistance = table.at(-1).distance;
    const point = (d) => atDistance(table, d, path, sample), first = point(0), last = point(endDistance);
    const prefix = checkpoint ? "CP" : deluxe ? "Deluxe" : "", role = (part) => `Base${part}Mesh${prefix}`;
    const frontDistance = Math.min(endDistance, extent("BaseFrontMesh"));
    const backDistance = Math.max(frontDistance, endDistance - extent("BaseEndMesh"));
    const frontEnd = point(frontDistance), backStart = point(backDistance);
    const dotLength = extent("DotMesh"), dotEnd = point(Math.min(endDistance, distanceAtTime(table, touch) + dotLength * 0.5));
    const middleStart = dotEnd.time <= backStart.time ? dotEnd : backStart;
    const innerLimit = intermediateEndTime + (note.kind === "switch-hold-swipe" ? SWITCH_FLICK_INNER_END_OFFSET : 0);
    const intermediate = point(Math.min(backDistance, distanceAtTime(table, innerLimit)));
    const innerEndStart = point(Math.max(0, distanceAtTime(table, intermediate.time) - extent("InnerEndMesh")));
    const middleEnd = innerEndStart.time >= middleStart.time ? innerEndStart : middleStart;
    const repeats = options.repeatSections ?? rules2.regularSections ?? 50, perfectReserve = rules2.sectionsToPerfectPoint ?? 6, endReserve = rules2.sectionsAtEnd ?? 3;
    const weights = switchGPUSectionWeights(path, { startTime: middleStart.time, endTime: middleEnd.time, time: Math.min(time, note.end), travelSeconds, budget: Math.max(0, repeats - perfectReserve - endReserve) });
    if (!weights.sections.length && weights.budget > 0) weights.sections.push({ sourceIndex: path.sections.length - 1, startTime: middleStart.time, endTime: middleStart.time, curve: false, weight: 1, count: weights.budget });
    const base = [{ role: role("Front"), a: first, b: frontEnd, phase: "front" }], inner = [], hazeSections = [];
    const pushInterpolated = (out, role2, a, b, count, phase) => {
      for (let i = 0; i < count; i++) out.push({ role: role2, a: { ...sample(path, mix2(a.time, b.time, i / count)), time: mix2(a.time, b.time, i / count) }, b: { ...sample(path, mix2(a.time, b.time, (i + 1) / count)), time: mix2(a.time, b.time, (i + 1) / count) }, phase });
    };
    pushInterpolated(base, role("Repeat"), frontEnd, middleStart, perfectReserve, "perfect-reserve");
    const dotStart = straightOffset(dotEnd, -dotLength, path);
    inner.push({ role: "DotMesh", a: dotStart, b: { ...dotEnd, tangent: dotEnd.splineTangent ?? dotEnd.tangent, widthMultiplier: 1 }, phase: "dot" });
    if (haze) {
      const center = straightOffset(dotEnd, -dotLength * 0.5, path), half = extent("HazeFrontMesh") * 0.5 * 3;
      hazeSections.push({ role: "HazeFrontMesh", a: straightOffset(center, -half, path, 4), b: straightOffset(center, half, path, 4), phase: "haze-front" });
      hazeSections.push({ role: "HazeRepeatMesh", a: center, b: middleStart, phase: "haze-bridge" });
    }
    for (const section of weights.sections) for (let i = 0; i < section.count; i++) {
      const ta = mix2(section.startTime, section.endTime, i / section.count), tb = mix2(section.startTime, section.endTime, (i + 1) / section.count);
      const a = { ...sample(path, ta), time: ta }, b = { ...sample(path, tb), time: tb };
      base.push({ role: role("Repeat"), a, b, phase: "middle" });
      inner.push({ role: "InnerRepeatMesh", a, b, phase: "middle" });
      if (haze) hazeSections.push({ role: "HazeRepeatMesh", a, b, phase: "middle" });
    }
    pushInterpolated(base, role("Repeat"), intermediate, backStart, endReserve, "end-reserve");
    base.push({ role: role("End"), a: backStart, b: last, phase: "end" });
    inner.push({ role: "InnerEndMesh", a: middleEnd, b: intermediate, phase: "inner-end" });
    if (haze) hazeSections.push({ role: "HazeEndMesh", a: middleEnd, b: point(distanceAtTime(table, middleEnd.time) + extent("HazeEndMesh")), phase: "haze-end" });
    const rim = (checkpoint || deluxe) && defs.BaseEndMeshRimCP?.mesh ? base.map((s) => ({ ...s, role: s.role.replace(/Mesh(?:CP|Deluxe)?$/, "MeshRimCP") })) : [];
    return { base, inner, haze: hazeSections, rim, weights, referenceWidth, yScale, vertexYOffset, tileWidth, topHeight: (regular.bounds.max[1] - regular.bounds.min[1]) * yScale, touchTime: touch, startBufferDuration, activePath: path, boundaries: { first, frontEnd, dotStart, dotEnd, middleStart, middleEnd, intermediate, backStart, last } };
  }
  function buildSwitchGPUGeometry(manifest, path, sampleAtTime, options = {}) {
    if (!path || !sampleAtTime) return [];
    const plan = switchGPUSectionPlan(manifest, path, sampleAtTime, options), out = [];
    const defs = manifest.definitions, meshes = manifest.meshes;
    const key = [plan.tileWidth, Boolean(options.overlaps), ...["base", "rim", "inner", "haze"].map((group) => `${plan[group]?.[0]?.role}:${plan[group]?.length}`)].join("|");
    let cache3 = geometryCache.get(manifest);
    if (!cache3) {
      cache3 = /* @__PURE__ */ new Map();
      geometryCache.set(manifest, cache3);
    }
    const cached = cache3.get(key);
    if (cached) {
      return cached.map((template) => {
        const vectors = new Float32Array(SWITCH_GPU_VECTOR_LIMIT * 4);
        const sections = template.sections.map((metadata, i) => {
          const section = plan[template.group][template.sectionStart + i];
          writeSwitchSectionVectors(vectors, i, section.a, section.b, plan.tileWidth);
          return { ...section, index: i, vertexOffset: metadata.vertexOffset, vertexCount: metadata.vertexCount };
        });
        return { ...template, vectors, sections };
      });
    }
    for (const group of ["base", "rim", "inner", "haze"]) {
      const sourceSections = plan[group];
      if (!sourceSections?.length) continue;
      let batch, previous, sourceSectionIndex = 0;
      const createBatch = (role) => {
        const material = switchMaterialForRole(role, { overlaps: options.overlaps }).material;
        batch = { material, role, group, sectionStart: sourceSectionIndex, vertices: [], normals: [], uv: [], uv2: [], uv3: [], tangents: [], indices: [], vectors: new Float32Array(SWITCH_GPU_VECTOR_LIMIT * 4), vectorCount: 0, vectorsPerSegment: 3, sections: [] };
        out.push(batch);
        previous = null;
      };
      for (const section of sourceSections) {
        const mesh = meshes[defs[section.role]?.mesh];
        if (!mesh) continue;
        if (!batch || batch.sections.length >= SWITCH_GPU_SECTIONS_PER_BATCH) createBatch(section.role);
        const sectionIndex = batch.sections.length, offset = batch.vertices.length / 3, bounds = mesh.bounds;
        const center = bounds.min.map((v, i) => (v + bounds.max[i]) * 0.5), span = bounds.max[0] - bounds.min[0];
        const yOffset = group === "base" ? 0 : plan.topHeight;
        writeSwitchSectionVectors(batch.vectors, sectionIndex, section.a, section.b, plan.tileWidth);
        batch.sections.push({ ...section, index: sectionIndex, vertexOffset: offset, vertexCount: mesh.vertices.length });
        batch.vectorCount = batch.sections.length * 3;
        for (let i = 0; i < mesh.vertices.length; i++) {
          const vertex = mesh.vertices[i], normal2 = mesh.normals[i] ?? [0, 1, 0];
          batch.vertices.push(f2(vertex[0] - center[0]), f2((vertex[1] - bounds.min[1]) * plan.yScale + yOffset), f2(vertex[2] - center[2]));
          batch.normals.push(...normal2);
          batch.uv.push(...mesh.uv[i]);
          batch.uv2.push(sectionIndex, 0);
          batch.uv3.push(f2(0.5 - (vertex[2] - center[2]) / plan.referenceWidth), f2(0.5 + (vertex[0] - center[0]) / span));
          batch.tangents.push(switchVertexDepth(section.role, vertex, mesh), 0, 0);
        }
        const remap = /* @__PURE__ */ new Map();
        if (previous && group !== "haze") {
          const prev = previous.mesh, pbounds = prev.bounds, pSpan = pbounds.max[0] - pbounds.min[0], epsilon = f2(1e-3);
          for (let i = 0; i < mesh.vertices.length; i++) {
            const v = mesh.vertices[i];
            if (Math.abs(v[0] - bounds.min[0]) >= epsilon) continue;
            let match = -1, best = Infinity;
            for (let j = 0; j < prev.vertices.length; j++) {
              const p = prev.vertices[j], mappedX = mix2(bounds.min[0], bounds.max[0], clamp4((pbounds.max[0] - p[0]) / pSpan));
              const d = (mappedX - v[0]) ** 2 + (p[1] - v[1]) ** 2 + (p[2] - v[2]) ** 2;
              if (d <= best) {
                best = d;
                match = j;
              }
            }
            if (match < 0 || Math.sqrt(best) >= epsilon) continue;
            let mapped = previous.offset + match;
            const differentUV = mesh.uv[i].some((v2, k) => Math.abs(v2 - prev.uv[match][k]) > 1e-4);
            const duplicateUV = section.role.includes("Repeat");
            if (differentUV && duplicateUV) {
              const duplicate = batch.vertices.length / 3;
              for (const [key2, width] of [["vertices", 3], ["normals", 3], ["uv2", 2], ["uv3", 2], ["tangents", 3]]) batch[key2].push(...batch[key2].slice(mapped * width, mapped * width + width));
              batch.uv.push(...mesh.uv[i]);
              mapped = duplicate;
            }
            remap.set(i, mapped);
          }
        }
        for (const index of mesh.indices) batch.indices.push(remap.get(index) ?? offset + index);
        previous = { mesh, offset };
        sourceSectionIndex++;
      }
    }
    cache3.set(key, out);
    return out;
  }

  // TuneTown/Resources/RhythmReference/native-switch-basic.mjs
  var f3 = Math.fround;
  var clamp5 = (v) => Math.max(0, Math.min(1, f3(v)));
  var lerp = (a, b, t) => f3(f3(a) + f3(f3(f3(b) - f3(a)) * t));
  var cache = /* @__PURE__ */ new WeakMap();
  function deformSwitchBasicBatch(batch, worldSpeed) {
    if (!(worldSpeed > 0)) throw new RangeError("A positive switch world speed is required.");
    const vertices = new Float32Array(batch.vertices.length), normals = new Float32Array(batch.normals.length), uv2 = new Float32Array(batch.uv2.length);
    const speed = f3(worldSpeed), vectors = batch.vectors;
    for (let i = 0; i < batch.vertices.length / 3; i++) {
      const section = Math.round(batch.uv2[i * 2]), offset = section * 12, u = clamp5(batch.uv3[i * 2]), v = clamp5(batch.uv3[i * 2 + 1]);
      if (section < 0 || offset + 12 > vectors.length) throw new RangeError("Invalid native switch section index.");
      const x = lerp(lerp(vectors[offset + 4], vectors[offset + 6], u), lerp(vectors[offset + 8], vectors[offset + 10], u), v);
      const z = lerp(lerp(vectors[offset + 5], vectors[offset + 7], u), lerp(vectors[offset + 9], vectors[offset + 11], u), v);
      vertices[i * 3] = x;
      vertices[i * 3 + 1] = batch.vertices[i * 3 + 1];
      vertices[i * 3 + 2] = z;
      const angle = lerp(vectors[offset], vectors[offset + 1], v), cosine = f3(Math.cos(angle)), sign = angle < 0 ? -1 : 1;
      const nx = f3(batch.normals[i * 3]), nz = f3(batch.normals[i * 3 + 2]);
      normals[i * 3] = f3(f3(cosine * nx) - f3(sign * nz));
      normals[i * 3 + 1] = batch.normals[i * 3 + 1];
      normals[i * 3 + 2] = f3(f3(sign * nx) + f3(cosine * nz));
      uv2[i * 2] = f3(z / speed);
    }
    return { ...batch, vertices, normals, uv2 };
  }
  function buildSwitchBasicGeometry(manifest, path, sampleAtTime, options = {}) {
    if (!path || !sampleAtTime) return [];
    const note = options.note ?? path.note, repeats = manifest.nativeRules.basicSections ?? 80;
    let paths = cache.get(manifest);
    if (!paths) {
      paths = /* @__PURE__ */ new WeakMap();
      cache.set(manifest, paths);
    }
    let variants = paths.get(path);
    if (!variants) {
      variants = /* @__PURE__ */ new Map();
      paths.set(path, variants);
    }
    const key = [!!options.checkpoint, !!options.deluxe, !!options.haze, !!options.overlaps, repeats, options.startBufferDuration ?? note.startBufferDuration, options.intermediateEndTime ?? note.intermediateEndTime].join("|");
    if (variants.has(key)) return variants.get(key);
    const initial = { ...options, note, time: -100, holding: false, touchTime: note.time, consumedTime: note.time, repeatSections: repeats };
    const batches = buildSwitchGPUGeometry(manifest, path, sampleAtTime, initial).map((batch) => {
      const result = deformSwitchBasicBatch(batch, path.worldSpeed);
      result.material = switchMaterialForRole(batch.role, { basic: true, overlaps: options.overlaps }).material;
      return result;
    });
    variants.set(key, batches);
    return batches;
  }

  // TuneTown/Resources/RhythmReference/native-track-transform.mjs
  var NORMAL_EPSILON = Math.fround(1e-5);
  var NATIVE_TRACK_SHADER_EPSILON = Math.fround(1e-4);
  var vector = (p) => [p.x ?? 0, p.y, p.z];
  var subtract = (a, b) => a.map((v, i) => v - b[i]);
  var dot2 = (a, b) => a.reduce((sum, v, i) => sum + v * b[i], 0);
  var cross2 = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  var normalize = (a) => {
    const length2 = Math.hypot(...a);
    return length2 > NORMAL_EPSILON ? a.map((v) => v / length2) : [0, 0, 0];
  };
  function nativeTrackPoint(track2, progress2) {
    const points = track2.points, distance = progress2 * track2.length;
    if (!points || points.length < 2) throw new Error("A native track needs at least two points");
    let index = 0;
    while (index < points.length - 1 && points[index + 1].distance <= distance) index++;
    const segment = Math.min(index, points.length - 2), a = points[segment], b = points[segment + 1];
    const fraction = (distance - a.distance) / (b.distance - a.distance);
    const av = vector(a), bv = vector(b), direction = normalize(subtract(bv, av));
    const normal2 = normalize(cross2(direction, [-1, 0, 0])).map((v) => v * 0.5);
    return { position: av.map((v, i) => v + (bv[i] - v) * fraction), direction, normal: normal2, progress: progress2, index };
  }
  function nativeTrackTransform(track2, progress2, sideOffset = 0, upOffset = 0) {
    const point = nativeTrackPoint(track2, progress2);
    const position = point.position.map((v, i) => v + point.normal[i] * upOffset + (i === 0 ? sideOffset : 0));
    const forward = point.direction.map((v) => -v), right = normalize(cross2(point.normal, forward));
    const up = cross2(forward, right);
    const objectToWorld = new Float32Array([
      ...right,
      0,
      ...up,
      0,
      ...forward,
      0,
      ...position,
      1
    ]);
    const worldToObject = new Float32Array([
      right[0],
      up[0],
      forward[0],
      0,
      right[1],
      up[1],
      forward[1],
      0,
      right[2],
      up[2],
      forward[2],
      0,
      -dot2(right, position),
      -dot2(up, position),
      -dot2(forward, position),
      1
    ]);
    return { ...point, position, objectToWorld, worldToObject };
  }
  function nativeSwitchProgress(track2, { startTime, endTime, normalizedSpeed }, songTime) {
    return Math.fround((Math.min(songTime, endTime) - startTime) * Math.fround(normalizedSpeed) + Math.fround(track2.perfectProgress));
  }
  function nativeSwitchTransform(track2, interaction, songTime) {
    return nativeTrackTransform(track2, nativeSwitchProgress(track2, interaction, songTime), (interaction.lane - (track2.centerLane ?? 1)) * track2.laneWidth);
  }
  function nativeTrackSpeeds(track2, travelModifier = 1, speed = track2.config.timeToPerfect) {
    const travelTime = Math.fround(Math.fround(speed) * Math.fround(travelModifier));
    const normalizedSpeed = Math.fround(Math.fround(track2.perfectProgress) / travelTime);
    return { normalizedSpeed, worldSpeed: Math.fround(normalizedSpeed * Math.fround(track2.length)) };
  }
  var nativeSwitchTimeToDistance = (time, worldSpeed) => Math.fround(Math.fround(worldSpeed) * time);
  function nativeTrackShaderUniforms(track2, {
    fadeStartProgress = track2.config.fadeStartProgress,
    fadeEndProgress = track2.config.fadeEndProgress,
    bendStartProgress = 0,
    bendEndProgress = 0
  } = {}) {
    const start = nativeTrackPoint(track2, 0).position, end = nativeTrackPoint(track2, 1).position;
    const dy = start[1] - end[1], dz = start[2] - end[2], length2 = Math.hypot(dy, dz);
    const bendDirection = length2 > NORMAL_EPSILON ? [-dz / length2, dy / length2] : [0, 0];
    const data = (from, to) => {
      const a = nativeTrackPoint(track2, from).position, b = nativeTrackPoint(track2, to).position;
      return new Float32Array([a[1], a[2], Math.max(Math.fround(b[1] - a[1]), NATIVE_TRACK_SHADER_EPSILON), Math.max(Math.fround(b[2] - a[2]), NATIVE_TRACK_SHADER_EPSILON)]);
    };
    return { bendDirection: new Float32Array(bendDirection), bendData: data(bendStartProgress, bendEndProgress), fadeData: data(fadeStartProgress, fadeEndProgress) };
  }

  // TuneTown/Resources/RhythmReference/native-switch-visual-uniforms.mjs
  var f4 = Math.fround;
  function nativeSwitchVisualUniforms({ note, startBufferDuration, consumedTime, holding = false, mainAlpha = 1, touchSplineTime, previousFadeEndTime, intermediateBeatsEndTime = note.end - note.time }) {
    const touch = touchSplineTime ?? (consumedTime === void 0 ? -100 : f4(consumedTime - note.time));
    const lastFade = f4(Math.min(touch, note.end - startBufferDuration));
    const fadeEndTime = holding ? lastFade : previousFadeEndTime ?? (consumedTime === void 0 ? -100 : lastFade);
    const from = intermediateBeatsEndTime - (startBufferDuration + startBufferDuration), to = intermediateBeatsEndTime - startBufferDuration;
    const tailAlpha = f4(touch < from ? 1 : touch > to ? 0 : 1 - (touch - from) / (to - from));
    const bodyAlpha = f4(mainAlpha);
    return { fadeEndTime, bodyAlpha, rimAlpha: bodyAlpha, innerAlpha: tailAlpha, hazeAlpha: tailAlpha, writesFadeEndTime: holding };
  }

  // TuneTown/Resources/RhythmReference/original-switch-renderer.mjs
  function applySourceState(gl, state2) {
    const factors = [gl.ZERO, gl.ONE, gl.DST_COLOR, gl.SRC_COLOR, gl.ONE_MINUS_DST_COLOR, gl.SRC_ALPHA, gl.ONE_MINUS_SRC_COLOR, gl.DST_ALPHA, gl.ONE_MINUS_DST_ALPHA, gl.SRC_ALPHA_SATURATE, gl.ONE_MINUS_SRC_ALPHA];
    const compare = [null, gl.NEVER, gl.LESS, gl.EQUAL, gl.LEQUAL, gl.GREATER, gl.NOTEQUAL, gl.GEQUAL, gl.ALWAYS], b = state2.blend;
    gl.enable(gl.BLEND);
    gl.blendEquation(gl.FUNC_ADD);
    gl.blendFuncSeparate(factors[b.srcBlend], factors[b.destBlend], factors[b.srcBlendAlpha], factors[b.destBlendAlpha]);
    gl.colorMask(!!(b.colMask & 8), !!(b.colMask & 4), !!(b.colMask & 2), !!(b.colMask & 1));
    if (state2.zTest) {
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(compare[state2.zTest]);
    } else gl.disable(gl.DEPTH_TEST);
    gl.depthMask(!!state2.zWrite);
    gl.frontFace(gl.CW);
    if (state2.culling) {
      gl.enable(gl.CULL_FACE);
      gl.cullFace(state2.culling === 2 ? gl.BACK : gl.FRONT);
    } else gl.disable(gl.CULL_FACE);
  }
  var OriginalSwitchRenderer = class {
    constructor(gl) {
      this.gl = gl;
      this.programs = /* @__PURE__ */ new Map();
      this.buffers = [];
      this.index = gl.createBuffer();
      this.consumed = /* @__PURE__ */ new Map();
    }
    async load() {
      const gl = this.gl;
      this.manifest = await (await fetch("assets/visuals/switch/manifest.json")).json();
      this.capabilities = { fragmentDepth: !!gl.getExtension("EXT_frag_depth"), maxVertexUniformVectors: gl.getParameter(gl.MAX_VERTEX_UNIFORM_VECTORS), gpu: false };
      const compile = async (id) => {
        const s = this.manifest.shaders[id];
        const program = await loadProgram(gl, s.webglVertex || s.vertex, s.webglFragment || s.fragment);
        this.programs.set(id, { program, u: uniformLocations(gl, program) });
      };
      for (const id of ["690", "716", ...this.capabilities.fragmentDepth ? ["709"] : []]) await compile(id);
      if (this.capabilities.maxVertexUniformVectors > 256) {
        try {
          for (const id of ["704", "710", ...this.capabilities.fragmentDepth ? ["719"] : []]) await compile(id);
          this.capabilities.gpu = true;
        } catch (error) {
          this.capabilities.gpuError = String(error.message);
        }
      }
      this.textures = await loadTextures(gl, this.manifest.textures);
    }
    prepare(notes, track2, chart, speed, engine, layout) {
      this.engine = engine;
      this.layout = layout;
      if (this.notes === notes && this.track === track2 && this.speed === speed) return;
      if (this.notes !== notes) this.consumed.clear();
      this.notes = notes;
      this.track = track2;
      this.speed = speed;
      this.overlap = classifySwitchOverlaps(notes, { bpm: chart.bpm });
      for (const note of notes) if (isSwitchHold(note)) {
        const { worldSpeed } = nativeTrackSpeeds(track2, stepValue(chart.travelModifiers, note.beat), speed);
        const path = buildSwitchPath(note, { worldSpeed, laneWidth: track2.laneWidth, tileWidth: track2.laneWidth * this.manifest.nativeRules.tileWidthLaneFraction });
        if (engine) engine.setSwitchPath(note.id, path);
        else note.switchPath = path;
      }
    }
    draw(notes, track2, time, chart, speed, rules2, palette, extraPasses = []) {
      const gl = this.gl, basic = this.engine?.deviceFeatures.basicSwitchHolds !== false || !this.capabilities.gpu, commands = [...extraPasses];
      const globals = nativeTrackShaderUniforms(track2);
      for (const note of notes) {
        if (!note.switchPath) continue;
        const finished = note.state === "hit", age = time - note.completedAt;
        if (finished && (age < 0 || age >= rules2.hitFeedback.fadeOutTime)) continue;
        const modifier = stepValue(chart.travelModifiers, note.beat), holding = note.state === "holding" && (this.engine.autoplay || note.touching);
        if (holding) this.consumed.set(note.id, Math.max(this.consumed.get(note.id) ?? note.time, Math.min(time, note.end)));
        const consumedTime = this.consumed.get(note.id), visualTime = finished ? note.completedAt : time;
        const hitAnimation = note.startResult !== void 0 && this.engine.debugTileHitAnimation !== false;
        const overlap = this.overlap.byId.get(note.id), overlaps = overlap?.overlaps && this.capabilities.fragmentDepth;
        const start = this.layout?.get(note.id)?.start;
        const startBufferDuration = start === void 0 ? track2.laneWidth * track2.config.interactionVisualAreaHeightToWidthRatio / (2 * note.switchPath.worldSpeed) : note.time - start;
        const options = { note, track: track2, time: visualTime, speed, modifier, travelSeconds: speed * modifier, holding, touchTime: time, consumedTime, startBufferDuration, checkpoint: note.checkpoint !== void 0, deluxe: chart.training || chart.deluxe, haze: note.checkpoint === void 0 && this.engine.debugTileVfx !== false && !hitAnimation, overlaps };
        const visualUniforms = nativeSwitchVisualUniforms({ note, startBufferDuration, consumedTime, holding, mainAlpha: finished ? 1 - (age / rules2.hitFeedback.fadeOutTime) ** 2 : 1 });
        const batches = (basic ? buildSwitchBasicGeometry : buildSwitchGPUGeometry)(this.manifest, note.switchPath, sampleSwitchPath, options);
        const pose = nativeSwitchTransform(track2, { startTime: note.time, endTime: note.end, lane: note.lane, normalizedSpeed: nativeTrackSpeeds(track2, modifier, speed).normalizedSpeed }, time);
        for (const batch of batches) {
          const selection = switchMaterialForRole(batch.role, { basic, overlaps }), material = this.manifest.materials[selection.material], entry = this.programs.get(material.shader);
          if (!entry || !batch.indices.length) continue;
          const inner = selection.nativeEnum === 22, haze = selection.nativeEnum === 23;
          const queue2 = inner ? this.manifest.renderQueues.inner : haze ? this.manifest.renderQueues.haze : overlaps ? this.manifest.renderQueues.overlap : this.manifest.renderQueues.body;
          commands.push({ batch, material, entry, pose, hitAnimation, fadeEndTime: visualUniforms.fadeEndTime, depthOffset: overlap?.depthOffset ?? 0, fade: inner ? visualUniforms.innerAlpha : haze ? visualUniforms.hazeAlpha : visualUniforms.bodyAlpha, inner, queue: queue2 });
        }
      }
      commands.sort((a, b) => a.queue - b.queue);
      for (const command of commands) {
        if (command.draw) {
          command.draw();
          continue;
        }
        const { batch, material, entry, pose, hitAnimation, fadeEndTime, depthOffset, fade, inner } = command;
        const { program, u } = entry;
        gl.useProgram(program);
        gl.uniform4fv(u("hlslcc_mtx4x4unity_ObjectToWorld[0]"), pose.objectToWorld);
        gl.uniform4fv(u("hlslcc_mtx4x4unity_WorldToObject[0]"), pose.worldToObject);
        gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixVP[0]"), track2.vp);
        gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixV[0]"), track2.view);
        for (const [key, value] of Object.entries(material.floats)) if (key !== "_VectorsPerSegment") gl.uniform1f(u(key), value);
        for (const [key, c] of Object.entries(material.colors)) gl.uniform4f(u(key), c.r, c.g, c.b, c.a);
        gl.uniform4fv(u("_TrackBendData"), globals.bendData);
        gl.uniform2fv(u("_TrackBendDirection"), globals.bendDirection);
        if (!basic) {
          gl.uniform4fv(u("_Vectors[0]"), batch.vectors);
          gl.uniform1i(u("_VectorsPerSegment"), 3);
        }
        gl.uniform4fv(u("_TrackFadeData"), globals.fadeData);
        gl.uniform1f(u("_DepthValueOffset"), depthOffset);
        gl.uniform1f(u("_InteractionAlpha"), fade);
        gl.uniform1f(u("_FadeEndTime"), fadeEndTime);
        gl.uniform1f(u("_FadeDuration"), material.floats._FadeDuration ?? this.manifest.shaders[material.shader].floatDefaults._FadeDuration ?? 0);
        const channel2 = hitAnimation && inner ? 0 : 1;
        gl.uniform1f(u("_SolidColorOverride"), hitAnimation ? 1 : 0);
        gl.uniform4f(u("_SolidColor"), channel2, channel2, channel2, 1);
        gl.uniform4fv(u("_TintColor"), new Float32Array(palette.glow));
        let slot = 0;
        for (const [name, definition] of Object.entries(material.textures)) {
          gl.uniform4f(u(name + "_ST"), definition.scale.x, definition.scale.y, definition.offset.x, definition.offset.y);
          gl.activeTexture(gl.TEXTURE0 + slot);
          gl.bindTexture(gl.TEXTURE_2D, this.textures.get(definition.texture));
          gl.uniform1i(u(name), slot++);
        }
        const attributes = [["in_POSITION0", 3, batch.vertices], ["in_NORMAL0", 3, batch.normals], ["in_TEXCOORD0", 2, batch.uv], ["in_TEXCOORD1", 2, batch.uv2], ["in_TANGENT0", 3, batch.tangents]];
        if (!basic) attributes.push(["in_TEXCOORD2", 2, batch.uv3]);
        uploadAttributes(gl, program, this.buffers, attributes);
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, this.index);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(batch.indices), gl.DYNAMIC_DRAW);
        applySourceState(gl, this.manifest.shaders[material.shader].renderState);
        gl.drawElements(gl.TRIANGLES, batch.indices.length, gl.UNSIGNED_SHORT, 0);
      }
      this.lastFrame = { mode: basic ? "basic" : "gpu", overlapPairs: this.overlap.pairs.length, depthDraws: commands.filter((c) => c.material && this.manifest.shaders[c.material.shader].renderState.zWrite).length, draws: commands.length, fragmentDepth: this.capabilities.fragmentDepth };
      gl.colorMask(true, true, true, true);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.depthMask(true);
      gl.depthFunc(gl.LEQUAL);
      gl.enable(gl.DEPTH_TEST);
      gl.frontFace(gl.CCW);
      gl.disable(gl.CULL_FACE);
    }
  };

  // TuneTown/Resources/RhythmReference/native-particles.mjs
  var clamp6 = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
  var lerp2 = (a, b, p) => a + (b - a) * p;
  var identity = () => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  var xyz = (v) => [v?.x || 0, v?.y || 0, v?.z || 0];
  var plus = (a, b) => a.map((v, i) => v + b[i]);
  var times = (a, b) => a.map((v) => v * b);
  var length = (v) => Math.hypot(...v);
  var normal = (v) => times(v, 1 / (length(v) || 1));
  var matrixPoint = (m, p, w = 1) => [m[0] * p[0] + m[4] * p[1] + m[8] * p[2] + m[12] * w, m[1] * p[0] + m[5] * p[1] + m[9] * p[2] + m[13] * w, m[2] * p[0] + m[6] * p[1] + m[10] * p[2] + m[14] * w];
  var matrixScale = (m) => [Math.hypot(m[0], m[1], m[2]), Math.hypot(m[4], m[5], m[6]), Math.hypot(m[8], m[9], m[10])];
  var mixMatrix = (a, b, p) => a.map((v, i) => lerp2(v, b[i], p));
  var f32 = Math.fround;
  var nativeRandomScale = f32(1 / 8388607);
  var UnityParticleRandom = class {
    constructor(seed = 1) {
      this.state = [seed >>> 0];
      for (let i = 1; i < 4; i++) this.state.push(Math.imul(this.state[i - 1], 1812433253) + 1 >>> 0);
    }
    uint32() {
      const s = this.state, t = (s[0] ^ s[0] << 11) >>> 0, next = (t ^ t >>> 8 ^ s[3] ^ s[3] >>> 19) >>> 0;
      this.state = [s[1], s[2], s[3], next];
      return next;
    }
    value() {
      return f32((this.uint32() & 8388607) * nativeRandomScale);
    }
  };
  var NATIVE_MAXIMUM_PARTICLE_TIMESTEP = 0.10000000149011612;
  function nativeParticleTimesteps(dt, maxStep = NATIVE_MAXIMUM_PARTICLE_TIMESTEP) {
    const count = Math.max(1, Math.ceil(Math.abs(dt) / maxStep));
    return Array(count).fill(dt / count);
  }
  function nativeClampVelocity(velocity, module, { dt, age = 0, life = 1, size = [1, 1, 1], random = 0.5 } = {}) {
    const t = clamp6(age / life), v = velocity.map(f32), dampen = clamp6(module.dampen ?? 1);
    const damping = f32(1 - f32(Math.pow(f32(1 - dampen), f32(Math.abs(dt) * 30))));
    if (dampen > 0) {
      if (module.separateAxis) for (let i = 0; i < 3; i++) {
        const limit = Math.abs(particleMinMax(module[["x", "y", "z"][i]], t, random)), speed2 = Math.abs(v[i]);
        if (speed2 > limit) v[i] = f32(Math.sign(v[i]) * f32(speed2 + f32(damping * f32(limit - speed2))));
      }
      else {
        const limit = Math.max(0, particleMinMax(module.magnitude, t, random)), speed2 = Math.hypot(...v);
        if (speed2 > limit && speed2 > 0) {
          const next = f32(speed2 + f32(damping * f32(limit - speed2)));
          for (let i = 0; i < 3; i++) v[i] = f32(v[i] / speed2 * next);
        }
      }
    }
    const drag = particleMinMax(module.drag, t, random), speed = Math.hypot(...v);
    if (drag && speed > 1e-15) {
      const radius = f32(Math.max(...size) * 0.5), area = module.multiplyDragByParticleSize ? f32(radius * f32(radius * f32(Math.PI))) : 1;
      const speedFactor = module.multiplyDragByParticleVelocity ? f32(speed * speed) : 1;
      const next = Math.max(0, f32(speed - f32(dt * f32(f32(drag * area) * speedFactor))));
      for (let i = 0; i < 3; i++) v[i] = f32(v[i] / speed * next);
    }
    return v;
  }
  function effectiveParticleMatrix(system, matrix, localScale, rotationMatrix) {
    const d = system.data || system;
    if (d.scalingMode !== 1 && d.scalingMode !== 2) return [...matrix];
    const own = d.scalingMode === 2 ? [1, 1, 1] : localScale || system.transformChain?.at(-1)?.scale || matrixScale(matrix), out = [...matrix];
    const rotation = d.scalingMode === 2 && rotationMatrix ? rotationMatrix : matrix;
    for (let axis = 0; axis < 3; axis++) {
      const size = Math.hypot(rotation[axis * 4], rotation[axis * 4 + 1], rotation[axis * 4 + 2]);
      for (let row = 0; row < 3; row++) out[axis * 4 + row] = (size ? rotation[axis * 4 + row] / size : axis === row ? 1 : 0) * own[axis];
    }
    return out;
  }
  function bezier(a, b, c, d, t) {
    const u = 1 - t;
    return u * u * u * a + 3 * u * u * t * b + 3 * u * t * t * c + t * t * t * d;
  }
  function particleCurve(keys, time) {
    if (!keys?.length) return 0;
    if (time <= keys[0].time) return keys[0].value;
    if (time >= keys.at(-1).time) return keys.at(-1).value;
    const j = keys.findIndex((k) => k.time > time), a = keys[j - 1], b = keys[j], dt = b.time - a.time;
    if (a.outSlope === null || b.inSlope === null || !Number.isFinite(a.outSlope) || !Number.isFinite(b.inSlope)) return a.value;
    const t = (time - a.time) / dt;
    if (a.weightedMode & 2 || b.weightedMode & 1) {
      const wa = a.weightedMode & 2 ? a.outWeight : 1 / 3, wb = b.weightedMode & 1 ? b.inWeight : 1 / 3;
      let lo = 0, hi = 1;
      for (let i = 0; i < 28; i++) {
        const mid = (lo + hi) / 2;
        if (bezier(0, wa, 1 - wb, 1, mid) < t) lo = mid;
        else hi = mid;
      }
      return bezier(a.value, a.value + a.outSlope * dt * wa, b.value - b.inSlope * dt * wb, b.value, (lo + hi) / 2);
    }
    return (2 * t ** 3 - 3 * t * t + 1) * a.value + (t ** 3 - 2 * t * t + t) * dt * a.outSlope + (-2 * t ** 3 + 3 * t * t) * b.value + (t ** 3 - t * t) * dt * b.inSlope;
  }
  function particleMinMax(curve, time = 0, random = 0.5) {
    if (!curve) return 0;
    switch (curve.minMaxState) {
      case 1:
        return (curve.scalar ?? 1) * particleCurve(curve.maxCurve?.m_Curve, time);
      case 2:
        return (curve.scalar ?? 1) * lerp2(particleCurve(curve.minCurve?.m_Curve, time), particleCurve(curve.maxCurve?.m_Curve, time), random);
      case 3:
        return lerp2(curve.minScalar ?? 0, curve.scalar ?? 0, random);
      default:
        return curve.scalar ?? 0;
    }
  }
  var color = (v) => [v?.r ?? 1, v?.g ?? 1, v?.b ?? 1, v?.a ?? 1];
  function gradientChannel(g, time, channel2) {
    const alpha = channel2 === 3, n = g?.[alpha ? "m_NumAlphaKeys" : "m_NumColorKeys"] || 0;
    if (!n) return 1;
    const keys = Array.from({ length: n }, (_, i) => ({ time: g[(alpha ? "atime" : "ctime") + i] / 65535, value: color(g["key" + i])[channel2] })).sort((a2, b2) => a2.time - b2.time);
    if (time <= keys[0].time) return keys[0].value;
    if (time >= keys.at(-1).time) return keys.at(-1).value;
    const b = keys.findIndex((k) => k.time > time), a = keys[b - 1];
    return g.m_Mode === 1 ? a.value : lerp2(a.value, keys[b].value, (time - a.time) / (keys[b].time - a.time));
  }
  function particleGradient(gradient, time = 0, random = 0.5) {
    if (!gradient) return [1, 1, 1, 1];
    const min = () => [0, 1, 2, 3].map((c) => gradientChannel(gradient.minGradient, time, c));
    const max = (t) => [0, 1, 2, 3].map((c) => gradientChannel(gradient.maxGradient, t, c));
    switch (gradient.minMaxState) {
      case 1:
        return max(time);
      case 2:
        return color(gradient.minColor).map((v, i) => lerp2(v, color(gradient.maxColor)[i], random));
      case 3: {
        const a = min(), b = max(time);
        return a.map((v, i) => lerp2(v, b[i], random));
      }
      case 4:
        return max(random);
      default:
        return color(gradient.maxColor);
    }
  }
  function integral(curve, time, random) {
    if (!curve || time <= 0) return 0;
    if (curve.minMaxState === 0 || curve.minMaxState === 3) return particleMinMax(curve, 0, random) * time;
    const exact = (keys) => {
      if (!keys?.length) return 0;
      let sum2 = keys[0].value * Math.min(time, Math.max(0, keys[0].time));
      for (let i = 1; i < keys.length; i++) {
        const a = keys[i - 1], b = keys[i], dt = b.time - a.time;
        if (time <= a.time) break;
        const u = clamp6((time - a.time) / dt);
        if (a.outSlope === null || b.inSlope === null) {
          sum2 += a.value * dt * u;
          continue;
        }
        const A = 2 * a.value - 2 * b.value + dt * (a.outSlope + b.inSlope), B = -3 * a.value + 3 * b.value - dt * (2 * a.outSlope + b.inSlope), C = dt * a.outSlope;
        sum2 += dt * (A * u ** 4 / 4 + B * u ** 3 / 3 + C * u * u / 2 + a.value * u);
      }
      if (time > keys.at(-1).time) sum2 += keys.at(-1).value * (time - Math.max(0, keys.at(-1).time));
      return sum2;
    };
    if (![...curve.minCurve?.m_Curve || [], ...curve.maxCurve?.m_Curve || []].some((k) => k.weightedMode)) {
      const b = exact(curve.maxCurve?.m_Curve);
      return (curve.scalar ?? 1) * (curve.minMaxState === 2 ? lerp2(exact(curve.minCurve?.m_Curve), b, random) : b);
    }
    const n = 24, h = time / n;
    let sum = particleMinMax(curve, 0, random) + particleMinMax(curve, time, random);
    for (let i = 1; i < n; i++) sum += (i % 2 ? 4 : 2) * particleMinMax(curve, i * h, random);
    return sum * h / 3;
  }
  function rotateEuler(p, euler2) {
    let [x, y, z] = p;
    const [rx, ry, rz] = euler2;
    [x, y] = [x * Math.cos(rz) - y * Math.sin(rz), x * Math.sin(rz) + y * Math.cos(rz)];
    [y, z] = [y * Math.cos(rx) - z * Math.sin(rx), y * Math.sin(rx) + z * Math.cos(rx)];
    return [x * Math.cos(ry) + z * Math.sin(ry), y, -x * Math.sin(ry) + z * Math.cos(ry)];
  }
  var ParticleEmitter = class {
    constructor(system, seed = 1) {
      this.system = system;
      this.data = system.data || system;
      this.seed = seed >>> 0;
      this.reset();
    }
    reset(time = 0) {
      this.randomState = new UnityParticleRandom(this.seed);
      this.start = time;
      this.last = time;
      this.previousMatrix = null;
      this.live = [];
      this.fraction = 0;
      this.first = true;
      this.physicsFrames = [];
      this.delay = particleMinMax(this.data.startDelay, 0, this.random());
      this.rateRandom = this.random();
      this.distanceRandom = this.random();
      this.emitterVelocity = [0, 0, 0];
      this.localScale = null;
      this.startColor = null;
      this.sizeMultiplier = 1;
      this.rotationMatrix = null;
      this.previousRotationMatrix = null;
      return this;
    }
    random() {
      return this.randomState.value();
    }
    phase(time) {
      const d = this.data, speed = d.simulationSpeed || 1, elapsed = (time - this.start) * speed - this.delay, duration = Math.max(1e-6, d.lengthInSec || 1);
      return d.looping ? (elapsed % duration + duration) % duration / duration : clamp6(elapsed / duration);
    }
    shape() {
      const shape = this.data.ShapeModule;
      if (!shape?.enabled) return { position: [0, 0, 0], direction: [0, 0, 1] };
      const radius = shape.radius?.value ?? 1, arc = (shape.arc?.value ?? 360) * Math.PI / 180, angle = this.random() * arc;
      const inner = radius * (1 - clamp6(shape.radiusThickness ?? 1)), r = Math.sqrt(lerp2(inner * inner, radius * radius, this.random()));
      let p = [0, 0, 0], direction = [0, 0, 1];
      if (shape.type === 12) p = [(this.random() * 2 - 1) * radius, 0, 0];
      else if (shape.type === 10) {
        p = [r * Math.cos(angle), r * Math.sin(angle), 0];
        direction = normal(p);
      } else if (shape.type === 4 || shape.type === 8) {
        p = [r * Math.cos(angle), r * Math.sin(angle), 0];
        const a = (shape.angle ?? 0) * Math.PI / 180;
        direction = normal([Math.cos(angle) * Math.sin(a) * r / (radius || 1), Math.sin(angle) * Math.sin(a) * r / (radius || 1), Math.cos(a)]);
        if (shape.type === 8) p = plus(p, times(direction, this.random() * (shape.length || 0)));
      } else if (shape.type === 5) p = [this.random() - 0.5, this.random() - 0.5, this.random() - 0.5];
      else {
        const z = this.random() * 2 - 1, theta = this.random() * Math.PI * 2;
        direction = [Math.sqrt(1 - z * z) * Math.cos(theta), Math.sqrt(1 - z * z) * Math.sin(theta), z];
        p = times(direction, Math.cbrt(this.random()) * radius);
      }
      const s = shape.m_Scale || { x: 1, y: 1, z: 1 }, e = xyz(shape.m_Rotation).map((v) => v * Math.PI / 180);
      p = plus(rotateEuler(p.map((v, i) => v * [s.x, s.y, s.z][i]), e), xyz(shape.m_Position));
      direction = rotateEuler(direction, e);
      const randomDirection = shape.randomDirectionAmount || 0;
      if (randomDirection) {
        const z = this.random() * 2 - 1, a = this.random() * Math.PI * 2, v = [Math.sqrt(1 - z * z) * Math.cos(a), Math.sqrt(1 - z * z) * Math.sin(a), z];
        direction = normal(direction.map((n, i) => lerp2(n, v[i], randomDirection)));
      }
      if (shape.sphericalDirectionAmount) direction = normal(direction.map((n, i) => lerp2(n, normal(p)[i], shape.sphericalDirectionAmount)));
      return { position: p, direction };
    }
    spawn(time, matrix, tint, rotationMatrix = this.rotationMatrix) {
      const d = this.data, initial = d.InitialModule;
      if (!initial?.enabled) return;
      const speed = d.simulationSpeed || 1, phase = this.phase(time), shape = this.shape(), world = d.moveWithTransform === 1;
      const emissionMatrix = effectiveParticleMatrix(this.system, matrix, this.localScale, rotationMatrix), shapeOnly = d.scalingMode === 2;
      const shapeWorld = matrixPoint(shapeOnly ? matrix : emissionMatrix, shape.position);
      const shapeOffset = shapeWorld.map((v, i) => v - emissionMatrix[12 + i]);
      const localPosition = shapeOnly ? [0, 1, 2].map((axis) => shapeOffset.reduce((sum, v, row) => sum + v * emissionMatrix[axis * 4 + row], 0)) : shape.position;
      const life = Math.max(0, particleMinMax(initial.startLifetime, phase, this.random()));
      if (!life) return;
      this.live = this.live.filter((p) => (time - p.birth) * speed < p.life);
      if (this.live.length >= Math.max(0, initial.maxNumParticles ?? 1e3)) return;
      const sizeX = particleMinMax(initial.startSize, phase, this.random()), size = (initial.size3D ? [sizeX, particleMinMax(initial.startSizeY, phase, this.random()), particleMinMax(initial.startSizeZ, phase, this.random())] : [sizeX, sizeX, sizeX]).map((v) => v * this.sizeMultiplier);
      let velocity = times(shape.direction, particleMinMax(initial.startSpeed, phase, this.random()));
      const rotation = initial.rotation3D ? [particleMinMax(initial.startRotationX, phase, this.random()), particleMinMax(initial.startRotationY, phase, this.random()), particleMinMax(initial.startRotation, phase, this.random())] : [0, 0, particleMinMax(initial.startRotation, phase, this.random())];
      if (this.random() < (initial.randomizeRotationDirection || 0)) for (let i = 0; i < 3; i++) rotation[i] *= -1;
      const inheritance = d.InheritVelocityModule, inheritRandom = this.random();
      if (world) {
        velocity = matrixPoint(emissionMatrix, velocity, 0);
        if (inheritance?.enabled && inheritance.m_Mode === 0) velocity = plus(velocity, times(this.emitterVelocity, particleMinMax(inheritance.m_Curve, 0, inheritRandom)));
      }
      const uv = d.UVModule, startFrame = particleMinMax(uv?.startFrame, phase, this.random());
      const particle = {
        birth: time,
        life,
        position: world ? shapeWorld : localPosition,
        velocity,
        size,
        rotation,
        color: this.startColor ? [...this.startColor] : particleGradient(initial.startColor, phase, this.random()).map((v, i) => v * tint[i]),
        world,
        worldScale: matrixScale(emissionMatrix),
        randoms: Array.from({ length: 9 }, () => this.random()),
        inheritRandom,
        startFrame,
        row: Math.floor(this.random() * (uv?.tilesY || 1)),
        flipU: this.random() < (uv?.flipU || 0),
        flipV: this.random() < (uv?.flipV || 0),
        gravity: particleMinMax(initial.gravityModifier, phase, this.random()),
        physics: { frame: this.physicsFrames.length, time, position: world ? [...shapeWorld] : [...localPosition], velocity: [...velocity] }
      };
      this.live.push(particle);
    }
    advance(time, matrix = identity(), { emitting = true, tint = [1, 1, 1, 1], startColor = null, localScale = null, sizeMultiplier = 1, rotationMatrix = null } = {}) {
      if (!Number.isFinite(time) || matrix.some((v) => !Number.isFinite(v))) return this;
      if (time < this.last - 1e-8) this.reset(time);
      this.localScale = localScale;
      this.startColor = startColor;
      this.sizeMultiplier = sizeMultiplier;
      this.rotationMatrix = rotationMatrix;
      const d = this.data, speed = d.simulationSpeed || 1, from = this.last, to = time, dt = Math.max(0, to - from), previous = this.previousMatrix || matrix;
      this.emitterVelocity = dt > 0 ? times(matrixPoint(matrix, [0, 0, 0]).map((v, i) => v - matrixPoint(previous, [0, 0, 0])[i]), 1 / dt) : [0, 0, 0];
      const emission = d.EmissionModule, activeStart = this.start + this.delay / speed, activeEnd = d.looping ? Infinity : activeStart + (d.lengthInSec || 1) / speed, births = [];
      if (emitting && emission?.enabled && to >= activeStart) {
        const a = Math.max(from, activeStart), b = Math.min(to, activeEnd), span = Math.max(0, b - a);
        if (span > 0) {
          const variable = [emission.rateOverTime, emission.rateOverDistance].some((c) => c?.minMaxState === 1 || c?.minMaxState === 2), steps = variable ? Math.min(4096, Math.max(1, Math.ceil(span * speed * 60))) : 1;
          for (let step = 0; step < steps; step++) {
            const t0 = a + span * step / steps, t1 = a + span * (step + 1) / steps, middle = (t0 + t1) / 2;
            const rate = Math.max(0, particleMinMax(emission.rateOverTime, this.phase(middle), this.rateRandom));
            const distance = Math.max(0, particleMinMax(emission.rateOverDistance, this.phase(middle), this.distanceRandom));
            const amount = (rate + distance * length(this.emitterVelocity)) * (t1 - t0) * speed, before = this.fraction, total = before + amount, count = Math.floor(total + 1e-10);
            for (let j = 1; j <= Math.min(count, 2e4) && births.length < 2e4; j++) {
              const when = lerp2(t0, t1, clamp6((j - before) / (amount || 1)));
              births.push({ time: when, count: 1 });
            }
            this.fraction = Math.max(0, total - count);
          }
        }
        const duration = Math.max(1e-6, d.lengthInSec || 1), elapsed0 = (from - this.start) * speed - this.delay, elapsed1 = (to - this.start) * speed - this.delay;
        const cycle0 = d.looping ? Math.max(0, Math.floor(elapsed0 / duration)) : 0, cycle1 = d.looping ? Math.max(0, Math.floor(elapsed1 / duration)) : 0;
        for (let cycle = cycle0; cycle <= Math.min(cycle1, cycle0 + 4096); cycle++) for (const burst of emission.m_Bursts || []) {
          const interval = burst.repeatInterval || 0.01, repeats = burst.cycleCount === 0 ? Math.ceil(duration / interval) : Math.max(1, burst.cycleCount || 1);
          for (let j = 0; j < Math.min(repeats, 1e4); j++) {
            const age = cycle * duration + burst.time + j * interval;
            if (age > cycle * duration + duration) break;
            const when = activeStart + age / speed;
            if (when > to + 1e-10 || when < from - 1e-10 || !this.first && when <= from + 1e-10 || when > activeEnd) continue;
            if (births.length < 2e4) births.push({ time: when, burst });
          }
        }
      }
      births.sort((a, b) => a.time - b.time);
      for (const birth of births) {
        let count = birth.count;
        if (birth.burst) count = this.random() <= (birth.burst.probability ?? 1) ? Math.max(0, Math.round(particleMinMax(birth.burst.countCurve, this.phase(birth.time), this.random()))) : 0;
        const at = dt ? clamp6((birth.time - from) / dt) : 1, birthMatrix = mixMatrix(previous, matrix, at);
        const rotation = rotationMatrix && this.previousRotationMatrix ? mixMatrix(this.previousRotationMatrix, rotationMatrix, at) : rotationMatrix;
        for (let i = 0; i < Math.min(count, Math.max(0, d.InitialModule?.maxNumParticles ?? 1e3)); i++) this.spawn(birth.time, birthMatrix, tint, rotation);
      }
      if (d.ClampVelocityModule?.enabled && dt > 0) {
        let at = from;
        for (const step of nativeParticleTimesteps(dt * speed, this.system.maximumParticleTimestep)) {
          const end = at + step / speed;
          this.physicsFrames.push({ from: at, to: end });
          at = end;
        }
      }
      this.live = this.live.filter((p) => (time - p.birth) * speed < p.life);
      this.previousMatrix = [...matrix];
      this.previousRotationMatrix = rotationMatrix ? [...rotationMatrix] : null;
      this.last = time;
      this.first = false;
      return this;
    }
    motion(p, age, size) {
      const module = this.data.ClampVelocityModule;
      if (!module?.enabled) return plus(plus(p.position, times(p.velocity, age)), [0, -4.905 * p.gravity * age * age, 0]);
      const speed = this.data.simulationSpeed || 1, target = p.birth + age / speed, cache3 = p.physics;
      if (target < cache3.time - 1e-10) {
        cache3.frame = 0;
        cache3.time = p.birth;
        cache3.position = [...p.position];
        cache3.velocity = [...p.velocity];
      }
      const integrate = (position2, velocity2, from2, to) => {
        const at = (from2 - p.birth) * speed, dt = (to - from2) * speed, t = clamp6(at / p.life), sizing = this.data.SizeModule;
        const factors = sizing?.enabled ? sizing.separateAxes ? [sizing.curve, sizing.y, sizing.z] : [sizing.curve, sizing.curve, sizing.curve] : null;
        const currentSize = p.size.map((v2, i) => v2 * (factors ? Math.max(0, particleMinMax(factors[i], t, p.randoms[sizing.separateAxes ? i : 0])) : 1));
        const v = [...velocity2];
        v[1] = f32(v[1] - 9.81 * p.gravity * dt);
        const next = nativeClampVelocity(v, module, { dt, age: at, life: p.life, size: currentSize, random: p.randoms[6] });
        return { position: position2.map((v2, i) => f32(v2 + f32(next[i] * dt))), velocity: next };
      };
      while (cache3.frame < this.physicsFrames.length) {
        const frame = this.physicsFrames[cache3.frame], from2 = Math.max(cache3.time, frame.from, p.birth);
        if (target < frame.to - 1e-10) return target > from2 ? integrate(cache3.position, cache3.velocity, from2, target).position : [...cache3.position];
        if (frame.to > from2) {
          const next = integrate(cache3.position, cache3.velocity, from2, frame.to);
          cache3.position = next.position;
          cache3.velocity = next.velocity;
          cache3.time = frame.to;
        }
        cache3.frame++;
      }
      let position = [...cache3.position], velocity = [...cache3.velocity], from = cache3.time;
      if (target > from) for (const dt of nativeParticleTimesteps((target - from) * speed, this.system.maximumParticleTimestep)) {
        const to = from + dt / speed, next = integrate(position, velocity, from, to);
        position = next.position;
        velocity = next.velocity;
        from = to;
      }
      return position;
    }
    particles(time, matrix = this.previousMatrix || identity()) {
      const d = this.data, speed = d.simulationSpeed || 1, result = [], simulationMatrix = effectiveParticleMatrix(this.system, matrix, this.localScale, this.rotationMatrix);
      for (const p of this.live) {
        const age = (time - p.birth) * speed;
        if (age < 0 || age >= p.life) continue;
        const t = clamp6(age / p.life), size = [...p.size], module = d.SizeModule, rotation = [...p.rotation];
        if (module?.enabled) {
          const factors = module.separateAxes ? [module.curve, module.y, module.z] : [module.curve, module.curve, module.curve];
          for (let i = 0; i < 3; i++) size[i] *= Math.max(0, particleMinMax(factors[i], t, p.randoms[module.separateAxes ? i : 0]));
        }
        const angular = d.RotationModule;
        if (angular?.enabled) {
          const curves = angular.separateAxes ? [angular.x, angular.y, angular.curve] : [null, null, angular.curve];
          for (let i = 0; i < 3; i++) if (curves[i]) rotation[i] += integral(curves[i], t, p.randoms[1 + i]) * p.life;
        }
        const colors = d.ColorModule?.enabled ? particleGradient(d.ColorModule.gradient, t, p.randoms[4]) : [1, 1, 1, 1];
        const rgba6 = p.color.map((v, i) => Math.max(0, v * colors[i]));
        rgba6[3] = clamp6(rgba6[3]);
        let position = this.motion(p, age, size);
        if (p.world && d.InheritVelocityModule?.enabled && d.InheritVelocityModule.m_Mode === 1) position = plus(position, times(this.emitterVelocity, integral(d.InheritVelocityModule.m_Curve, t, p.inheritRandom) * p.life));
        if (!p.world) position = matrixPoint(simulationMatrix, position);
        const scale2 = d.scalingMode === 2 ? [1, 1, 1] : d.scalingMode === 1 ? matrixScale(simulationMatrix) : p.world ? p.worldScale : matrixScale(matrix);
        for (let i = 0; i < 3; i++) size[i] = Math.max(0, size[i] * scale2[i]);
        let uv = [0, 0, 1, 1];
        const sheet = d.UVModule;
        if (sheet?.enabled) {
          const nx = Math.max(1, sheet.tilesX || 1), ny = Math.max(1, sheet.tilesY || 1), total = sheet.animationType === 1 ? nx : nx * ny;
          let phase = t;
          if (sheet.timeMode === 1) {
            const a = sheet.speedRange?.x || 0, b = sheet.speedRange?.y || 1;
            phase = clamp6((length(p.velocity) - a) / (b - a || 1));
          } else if (sheet.timeMode === 2) phase = age * (sheet.fps || 30) / total;
          const frame = p.startFrame + particleMinMax(sheet.frameOverTime, phase, p.randoms[5]) * (sheet.cycles || 1);
          const index = Math.floor((frame % 1 + 1) % 1 * total), x = index % nx, y = sheet.animationType === 1 ? sheet.rowMode === 1 ? p.row : sheet.rowIndex || 0 : Math.floor(index / nx);
          uv = [x / nx, 1 - (y + 1) / ny, (x + 1) / nx, 1 - y / ny];
        }
        if (p.flipU) [uv[0], uv[2]] = [uv[2], uv[0]];
        if (p.flipV) [uv[1], uv[3]] = [uv[3], uv[1]];
        result.push({
          position,
          size,
          rotation,
          color: rgba6,
          uv,
          alignment: this.system.renderer?.m_RenderAlignment ?? 0,
          pivot: xyz(this.system.renderer?.m_Pivot),
          material: this.system.materials?.[0] ?? null
        });
      }
      return result;
    }
  };

  // TuneTown/Resources/RhythmReference/native-animation.mjs
  function animationCurve(keys, time, component4) {
    if (!component4) return particleCurve(keys, time);
    return particleCurve(keys.map((k) => ({ ...k, value: k.value?.[component4], inSlope: k.inSlope?.[component4], outSlope: k.outSlope?.[component4], inWeight: typeof k.inWeight === "object" ? k.inWeight[component4] : k.inWeight, outWeight: typeof k.outWeight === "object" ? k.outWeight[component4] : k.outWeight })), time);
  }

  // TuneTown/Resources/RhythmReference/original-effects.mjs
  function multiply(a, b) {
    const m = new Float64Array(16);
    for (let c = 0; c < 4; c++) for (let r = 0; r < 4; r++) for (let k = 0; k < 4; k++) m[c * 4 + r] += a[k * 4 + r] * b[c * 4 + k];
    return m;
  }
  function compose(p, q2, s) {
    const [x, y, z, w] = q2, n = Math.hypot(...q2) || 1, xx = x / n, yy = y / n, zz = z / n, ww = w / n;
    return [
      (1 - 2 * (yy * yy + zz * zz)) * s[0],
      2 * (xx * yy + ww * zz) * s[0],
      2 * (xx * zz - ww * yy) * s[0],
      0,
      2 * (xx * yy - ww * zz) * s[1],
      (1 - 2 * (xx * xx + zz * zz)) * s[1],
      2 * (yy * zz + ww * xx) * s[1],
      0,
      2 * (xx * zz + ww * yy) * s[2],
      2 * (yy * zz - ww * xx) * s[2],
      (1 - 2 * (xx * xx + yy * yy)) * s[2],
      0,
      ...p,
      1
    ];
  }
  var identity2 = () => compose([0, 0, 0], [0, 0, 0, 1], [1, 1, 1]);
  var transform = (m, x, y, z = 0) => [m[0] * x + m[4] * y + m[8] * z + m[12], m[1] * x + m[5] * y + m[9] * z + m[13], m[2] * x + m[6] * y + m[10] * z + m[14]];
  function flatten(root) {
    const nodes = [];
    function visit(n, path, parent) {
      const id = nodes.length;
      nodes.push({ ...n, path, parent });
      for (const child of n.children) visit(child, path ? path + "/" + child.name : child.name, id);
    }
    visit(root, "", -1);
    return nodes;
  }
  function applySpriteColorLinks(nodes) {
    const renderers = new Map(nodes.filter((n) => n.spriteRenderer).map((n) => [n.spriteRenderer, n]));
    for (const n of nodes) {
      if (!n.visible) continue;
      for (const c of n.components || []) {
        if (c.class !== "SpriteRendererColorLink" || !c.data.m_Enabled) continue;
        const file = c.key.slice(0, c.key.lastIndexOf(":"));
        const source = renderers.get(file + ":" + c.data.src.m_PathID);
        if (!source) continue;
        for (const ref of [...c.data.targets].reverse()) {
          const target = renderers.get(file + ":" + ref.m_PathID);
          if (!target) continue;
          target.enabled = source.color[3] > 0;
          if (target.enabled) target.color = [...source.color];
        }
      }
    }
  }
  function impactSpriteGeometry(sprite, node) {
    const [w, h] = node.drawMode === 1 ? node.spriteSize : sprite.size, [px, py] = sprite.pivot;
    const sx = node.flipX ? -1 : 1, sy = node.flipY ? -1 : 1;
    return {
      vertices: [[-w * px, -h * py, 0], [w * (1 - px), -h * py, 0], [-w * px, h * (1 - py), 0], [w * (1 - px), h * (1 - py), 0]].map(([x, y, z]) => [x * sx, y * sy, z]),
      uv: [[0, 0], [1, 0], [0, 1], [1, 1]],
      indices: [0, 1, 2, 2, 1, 3]
    };
  }
  var OriginalEffects = class {
    constructor(scene2) {
      if (scene2) this.initialize(scene2);
    }
    async load() {
      return this.initialize(await (await fetch("assets/visuals/effects/scene.json")).json());
    }
    initialize(scene2) {
      this.scene = scene2;
      for (const impact of Object.values(this.scene.impacts)) {
        impact.nodes = flatten(impact.root);
        impact.clipData = this.scene.clips[impact.clip];
        impact.curves = [];
        impact.duration = 0;
        for (const [name, property] of [["m_PositionCurves", "position"], ["m_ScaleCurves", "scale"], ["m_RotationCurves", "rotation"], ["m_EulerCurves", "euler"], ["m_FloatCurves", "float"]])
          for (const c of impact.clipData[name] || []) {
            const index = impact.nodes.findIndex((n) => n.path === c.path);
            if (index < 0) continue;
            const keys = c.curve.m_Curve;
            if (!keys.length) continue;
            impact.duration = Math.max(impact.duration, keys.at(-1).time);
            impact.curves.push({ ...c, index, property, keys });
          }
        let parent = identity2();
        for (const a of [...impact.ancestors].reverse()) {
          if (["Logo", "PortraitRhythmVisualizer"].includes(a.name)) continue;
          parent = multiply(parent, compose(a.position, a.rotation, a.scale));
        }
        impact.parentMatrix = parent;
      }
      this.ready = true;
      return this;
    }
    commands(time, chart, rules2, engine) {
      if (!this.ready) return [];
      const live = [];
      for (const event of chart.visualImpacts || []) {
        if (event.time > time) break;
        for (const id of event.ids) {
          const impact = this.scene.impacts[id];
          if (impact && time - event.time <= impact.duration) live.push({ impact, age: time - event.time });
        }
      }
      const draws = [];
      for (const { impact, age } of live) {
        const nodes = impact.nodes.map((n) => ({ ...n, position: [...n.position], scale: [...n.scale], rotation: [...n.rotation], color: n.color ? [...n.color] : [1, 1, 1, 1] }));
        for (const c of impact.curves) {
          const n = nodes[c.index];
          if (c.property === "float") {
            const value = animationCurve(c.keys, age), attr = c.attribute;
            if (attr.startsWith("m_Color.")) n.color["rgba".indexOf(attr.at(-1))] = value;
            else if (attr === "m_IsActive") n.active = value >= 0.5;
            else if (attr === "m_Enabled") n.enabled = value >= 0.5;
          } else {
            const v = (c.property === "rotation" ? ["x", "y", "z", "w"] : ["x", "y", "z"]).map((k) => animationCurve(c.keys, age, k));
            if (c.property === "euler") {
              const [x, y, z] = v.map((a) => a * Math.PI / 360);
              n.rotation = [Math.sin(x) * Math.cos(y) * Math.cos(z) + Math.cos(x) * Math.sin(y) * Math.sin(z), Math.cos(x) * Math.sin(y) * Math.cos(z) - Math.sin(x) * Math.cos(y) * Math.sin(z), Math.cos(x) * Math.cos(y) * Math.sin(z) - Math.sin(x) * Math.sin(y) * Math.cos(z), Math.cos(x) * Math.cos(y) * Math.cos(z) + Math.sin(x) * Math.sin(y) * Math.sin(z)];
            } else n[c.property] = v;
          }
        }
        for (const n of nodes) {
          const parent = n.parent < 0 ? impact.parentMatrix : nodes[n.parent].matrix;
          n.matrix = multiply(parent, compose(n.position, n.rotation, n.scale));
          n.visible = (n.parent < 0 || nodes[n.parent].visible) && (n.parent < 0 || n.active);
        }
        applySpriteColorLinks(nodes);
        for (const n of nodes) if (n.sprite && n.visible && n.enabled && n.color[3] > 0) draws.push(n);
      }
      return draws.sort((a, b) => a.order - b.order).map((n) => {
        const sprite = this.scene.sprites[n.sprite], geometry2 = impactSpriteGeometry(sprite, n);
        return { name: n.name, url: sprite.url, ...geometry2, vertices: geometry2.vertices.map((v) => transform(n.matrix, ...v)), colors: Array.from({ length: 4 }, () => n.color), material: this.scene.materials[n.materials[0]], blend: "additive", order: n.order };
      });
    }
  };

  // TuneTown/Resources/RhythmReference/native-colors.mjs
  var rgba2 = (hex3) => {
    const v = hex3.replace("#", "").match(/../g).map((c) => parseInt(c, 16) / 255);
    return v.length === 3 ? [...v, 1] : v;
  };
  function streakPalette(index, chart, rules2) {
    const rowIndex = rules2.background.streakVisuals[chart.difficultyId]?.[index]?.songColorIndex ?? Math.min(index + 1, chart.streakColors.length - 1);
    const row = chart.streakColors[rowIndex] || {}, defaults = rules2.colorDefaults;
    return Object.fromEntries(Object.keys(defaults).map((key) => [key, rgba2(key === "base" ? rules2.streakMilestones[chart.difficultyId]?.[index]?.color || defaults.base : key === "perfectText" ? row.inverted ? defaults.perfectTextInverted : defaults.perfectText : row[key] || defaults[key])]));
  }
  var blend = (a, b, p) => Object.fromEntries(Object.keys(a).map((k) => [k, a[k].map((v, i) => v + (b[k][i] - v) * p)]));
  function streakPaletteAt(time, chart, rules2, events) {
    let from = streakPalette(-1, chart, rules2), to = from, start = -Infinity, index = -1;
    const at = (t) => blend(from, to, clamp3((t - start) / rules2.colorTweenSeconds) ** 2);
    for (const event of events) {
      if (event.time > time) break;
      if (event.index === index) continue;
      from = at(event.time);
      to = streakPalette(event.index, chart, rules2);
      start = event.time;
      index = event.index;
    }
    return at(time);
  }

  // TuneTown/Resources/RhythmReference/checkpoint-flow.mjs
  var clamp7 = (v) => Math.min(1, Math.max(0, v));
  function ease(action, time) {
    const t = clamp7(time), settings = action.Ease;
    if (settings?.Ease === 37) return particleCurve(settings.Curve.m_Curve, t);
    return t;
  }
  function checkpointSpriteCommands(checkpoint, age, origin, referenceScale = 1) {
    if (!checkpoint || age < 0 || age > checkpoint.duration) return [];
    return checkpoint.sprites.map((sprite) => {
      let alpha = sprite.color[3], scale2 = [...sprite.scale];
      for (const step of checkpoint.steps) {
        if (step.Target.m_PathID !== sprite.gameObject) continue;
        for (const record of step.actions) {
          const a = record.data;
          if (!a.Enabled) continue;
          const p = ease(a, (age - step.time - step.Delay) / step.Duration);
          if (record.type.class === "UIAnimFadeAction") {
            const from = a.Direction === 0 ? a.Alpha : sprite.color[3], to = a.Direction === 0 ? sprite.color[3] : a.Alpha;
            alpha = from + (to - from) * p;
          } else if (record.type.class === "UIAnimScaleAction") {
            const value = [a.Scale.x, a.Scale.y, a.Scale.z];
            const from = a.Direction === 0 ? value : sprite.scale, to = a.Direction === 0 ? sprite.scale : value;
            scale2 = from.map((v, i) => v + (to[i] - v) * p);
          }
        }
      }
      return {
        url: sprite.url,
        x: origin.x + sprite.position[0] * referenceScale,
        y: origin.y - sprite.position[1] * referenceScale,
        width: sprite.size[0] * referenceScale,
        height: sprite.size[1] * referenceScale,
        scale: scale2.slice(0, 2),
        rotation: 0,
        color: [...sprite.color.slice(0, 3), clamp7(alpha)],
        blend: "lighter"
      };
    }).filter((command) => command.color[3] > 0);
  }
  var CheckpointFrameQueue = class {
    constructor(frameDelay = 4) {
      this.delay = frameDelay;
      this.pending = [];
    }
    add(event) {
      this.pending.push({ ...event, remaining: this.delay });
    }
    advance() {
      const ready2 = [];
      for (const event of this.pending) if (--event.remaining <= 0) ready2.push(event);
      this.pending = this.pending.filter((event) => event.remaining > 0);
      return ready2;
    }
  };

  // TuneTown/Resources/RhythmReference/original-particles.mjs
  var norm2 = (v) => {
    const n = Math.hypot(...v) || 1;
    return v.map((x) => x / n);
  };
  var cross3 = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  var hex = (color3) => {
    if (Array.isArray(color3)) return color3.length === 3 ? [...color3, 1] : [...color3];
    const v = (color3 || "#FFFFFF").replace("#", "").match(/../g).map((x) => parseInt(x, 16) / 255);
    return v.length === 3 ? [...v, 1] : v;
  };
  var clamp8 = (v) => Math.min(1, Math.max(0, v));
  function walk(node, fn) {
    fn(node);
    for (const child of node.children) walk(child, fn);
  }
  function euler([x, y, z]) {
    const a = x / 2, b = y / 2, c = z / 2;
    return [Math.sin(a) * Math.cos(b) * Math.cos(c) + Math.cos(a) * Math.sin(b) * Math.sin(c), Math.cos(a) * Math.sin(b) * Math.cos(c) - Math.sin(a) * Math.cos(b) * Math.sin(c), Math.cos(a) * Math.cos(b) * Math.sin(c) - Math.sin(a) * Math.sin(b) * Math.cos(c), Math.cos(a) * Math.cos(b) * Math.cos(c) + Math.sin(a) * Math.sin(b) * Math.sin(c)];
  }
  function buildParticleGroups(manifest) {
    const groups = /* @__PURE__ */ new Map();
    for (const [name, prefab] of Object.entries(manifest.prefabs)) {
      const components = /* @__PURE__ */ new Map();
      walk(prefab, (n) => {
        for (const c of n.components) components.set(c.key, c);
      });
      const controller = prefab.components.find((c) => c.class.endsWith("InteractionVisual3DBendy"))?.data;
      if (!controller?.visualIntensityVFX?.m_PathID) continue;
      const vfx = components.get("scene:" + controller.visualIntensityVFX.m_PathID)?.data;
      if (!vfx) continue;
      const definition = components.get("scene:" + vfx.vfxDefinition.m_PathID)?.data;
      const colorDefinition = components.get("scene:" + vfx.colorDefinition.m_PathID)?.data;
      const ptr = controller.standardTapMesh || controller.standardHoldMesh || controller.standardHoldFlickMesh || controller.interactionBodyMesh;
      const mesh = components.get("scene:" + ptr?.m_PathID) || [...components.values()].find((c) => c.data.cacheName === "HoldNoteTap");
      groups.set(name, {
        systems: vfx.particleSystems.map((p) => "scene:" + p.m_PathID),
        minimum: definition?.IntensityLevelForPlay ?? 3,
        colorSource: vfx.defaultColorSource,
        alternateColorSource: vfx.alternateColorSource,
        colorDefinition,
        definition,
        mesh: mesh?.mesh,
        widthScale: mesh?.data.widthScale ?? 0.9,
        heightScale: controller.vfxHeightScale ?? null
      });
    }
    return groups;
  }
  function particleGroupDimensions(group, laneWidth) {
    const scale2 = laneWidth * group.widthScale / (group.mesh?.size[2] || 1);
    return { scale: scale2, rootHeight: group.heightScale === null ? null : scale2 * (group.mesh?.size[1] || 0) * group.heightScale };
  }
  function additionalParticleSize(definition, intensity) {
    const start = definition?.LevelForSizeMultiplierStart ?? 0, end = definition?.LevelForSizeMultiplierEnd ?? 0;
    if (intensity >= end) return definition?.SizeMultiplierEnd ?? 0;
    if (intensity < start) return 0;
    return (definition?.SizeMultiplierStart ?? 0) + clamp8((intensity - start) / (end - start)) * ((definition?.SizeMultiplierEnd ?? 0) - (definition?.SizeMultiplierStart ?? 0));
  }
  function particleSystemMatrix(system, root, { rootHeight = null, transformScale = 1, scaledSystems = [] } = {}) {
    let matrix = root;
    const selected = new Set(scaledSystems);
    for (const t of system.transformChain.slice(1)) {
      const position = t.name === "PerfectLineEffectsRoot" && rootHeight !== null ? [t.position[0], rootHeight, t.position[2]] : t.position;
      const scale2 = selected.has(t.particle) ? t.scale.map((v) => v * transformScale) : t.scale;
      matrix = multiply(matrix, compose(position, t.rotation, scale2));
    }
    return matrix;
  }
  function sourceParticleColor(source, chart, songColors, palette) {
    const original = songColors?.[chart.source?.songId] || {};
    if (source >= 1 && source <= 4 && chart.trackSkinVfxColor) return hex(chart.trackSkinVfxColor);
    switch (source) {
      case 1:
        return hex(original.base || chart.color);
      case 2:
        return hex(original.dark || chart.darkColor);
      case 3:
        return hex(original.vfx || chart.vfxColor);
      case 4:
        return hex(original.vfxAlternative || chart.vfxAlternativeColor);
      case 5:
        return palette?.vfx || [1, 1, 1, 1];
      case 6:
        return palette?.glow || [1, 1, 1, 1];
      case 7:
        return palette?.whizzbang || [1, 1, 1, 1];
      case 8:
        return palette?.speaker || [1, 1, 1, 1];
      case 9:
        return palette?.score || [1, 1, 1, 1];
      case 10:
        return palette?.stage || [1, 1, 1, 1];
      default:
        return [1, 1, 1, 1];
    }
  }
  var ParticleColorState = class {
    constructor(definition) {
      this.definition = definition || { DefaultColorIntensity: 0, IntensityLevelForChange: 3, ColorIntensityAtLevelForChange: 1 };
      this.initial = true;
    }
    update(time, intensity, defaultColor, alternateColor, override = null) {
      const d = this.definition, target = intensity >= d.IntensityLevelForChange ? d.ColorIntensityAtLevelForChange : d.DefaultColorIntensity;
      const at = (t) => this.from + (this.to - this.from) * clamp8((t - this.start) / 0.5) ** 2;
      if (this.initial) {
        this.initial = false;
        this.from = this.to = target;
        this.start = time;
      }
      if (target !== this.to) {
        this.from = at(time);
        this.to = target;
        this.start = time;
      }
      const p = at(time);
      return override ? hex(override) : defaultColor.map((v, i) => v + (alternateColor[i] - v) * p);
    }
  };
  function noteParticlePose(note, time, track2, chart, speed, rules2) {
    const modifier = stepValue(chart.travelModifiers, note.beat), switching = isSwitchHold(note);
    let progress2;
    if (switching) progress2 = track2.progress(Math.min(time, note.end), note.time, modifier, speed);
    else if (note.state === "holding" || note.state === "hit") {
      const grade = isHold(note) ? note.startResult : note.lastResult, type = { "PERFECT+": 6, PERFECT: 2, GREAT: 3, BAD: 4 }[grade];
      const hit = isHold(note) ? note.time + (note.startDelta || 0) : note.completedAt;
      progress2 = rules2.snapScoreTypes.includes(type) ? track2.perfectProgress : track2.progress(hit, note.time, modifier, speed);
    } else progress2 = track2.progress(time, note.time, modifier, speed);
    const collectable = note.collectableType ?? (note.checkpoint !== void 0 ? 1 : 0);
    const hasVfx = hasTailSwipe(note) && !switching ? true : note.kind === "tap" ? collectable === 0 : collectable !== 1;
    const beforeHit = note.state === "hit" && time < note.completedAt || note.state === "holding" && time < note.time + (note.startDelta || 0);
    const visible = hasVfx && !beforeHit && note.state !== "missed" && progress2 >= 0 && progress2 <= 1.35 && time < (note.completedAt ?? Infinity) + rules2.hitFeedback.fadeOutTime;
    return { progress: progress2, lane: note.lane, visible };
  }
  function particleBillboardAxes(p, matrix, camera = [0, 0, -10]) {
    let right, up, forward;
    if (p.alignment === 2) {
      right = norm2(matrix.slice(0, 3));
      up = norm2(matrix.slice(4, 7));
      forward = norm2(matrix.slice(8, 11));
    } else if (p.alignment === 3) {
      forward = norm2(camera.map((v, i) => v - p.position[i]));
      right = cross3(forward, [0, 1, 0]);
      if (Math.hypot(...right) < 1e-8) right = cross3(forward, [1, 0, 0]);
      right = norm2(right);
      up = norm2(cross3(right, forward));
    } else {
      right = [1, 0, 0];
      up = [0, 1, 0];
      forward = [0, 0, -1];
    }
    const rotation = compose([0, 0, 0], euler(p.rotation), [1, 1, 1]);
    const axis = (column) => right.map((v, i) => v * rotation[column] + up[i] * rotation[column + 1] + forward[i] * rotation[column + 2]);
    return { right: axis(0), up: axis(4), forward: axis(8) };
  }
  function particleQuad(p, matrix, camera) {
    const { right: r, up: v, forward: f5 } = particleBillboardAxes(p, matrix, camera), [u0, v0, u1, v1] = p.uv, pivot = p.pivot || [0, 0, 0];
    const center = p.position.map((c, i) => c - r[i] * pivot[0] * p.size[0] - v[i] * pivot[1] * p.size[1] - f5[i] * pivot[2] * p.size[2]), positions = [], uvs = [];
    for (const [x, y, tu, tv] of [[-0.5, -0.5, u0, v0], [0.5, -0.5, u1, v0], [-0.5, 0.5, u0, v1], [-0.5, 0.5, u0, v1], [0.5, -0.5, u1, v0], [0.5, 0.5, u1, v1]]) {
      positions.push(...center.map((c, i) => c + r[i] * x * p.size[0] + v[i] * y * p.size[1]));
      uvs.push(tu, tv);
    }
    return { positions, uvs };
  }
  var OriginalParticles = class {
    constructor(gl) {
      this.gl = gl;
      this.buffers = [];
      this.instances = /* @__PURE__ */ new Map();
      this.bursts = [];
      this.seenStars = /* @__PURE__ */ new Set();
      this.programs = /* @__PURE__ */ new Map();
      this.groups = /* @__PURE__ */ new Map();
    }
    async load(manifestURL = "assets/visuals/particles/manifest.json") {
      const gl = this.gl;
      this.manifest = await (await fetch(manifestURL)).json();
      for (const [id, s] of Object.entries(this.manifest.shaders)) {
        const program = await loadProgram(gl, s.vertex, s.fragment);
        this.programs.set(id, { program, u: uniformLocations(gl, program) });
      }
      this.textures = await loadTextures(gl, this.manifest.textures);
      this.checkpointImages = new Map(await Promise.all((this.manifest.checkpoint?.sprites || []).map(async (sprite) => {
        const image = new Image();
        image.src = assetURL(sprite.url);
        await image.decode();
        return [sprite.url, image];
      })));
      this.groups = buildParticleGroups(this.manifest);
    }
    reset(notes) {
      this.notes = notes;
      this.instances.clear();
      this.bursts = [];
      this.seenStars.clear();
      this.checkpointSprites = [];
      this.checkpointQueue = new CheckpointFrameQueue(this.manifest.checkpoint?.uiFrameDelay ?? 4);
      this.lastTime = -Infinity;
      this.seed = Math.random() * 4294967296 >>> 0;
    }
    systemMatrix(system, root, settings) {
      return particleSystemMatrix(system, root, settings);
    }
    draw(time, notes, track2, chart, speed, rules2, engine) {
      if (this.notes !== notes) this.reset(notes);
      if (time < this.lastTime - 1e-5) this.instances.clear();
      this.lastTime = time;
      const tier = engine.streakEvents.findLast((e) => e.time <= time)?.index ?? -1, intensity = rules2.background.streakVisuals[chart.difficultyId]?.[tier]?.intensity ?? 0;
      const batches = /* @__PURE__ */ new Map(), add3 = (particle, matrix, hud2 = false) => {
        const material = this.manifest.materials[particle.material];
        if (!material || particle.color[3] < 1e-4) return;
        const key = particle.material + (hud2 ? ":hud" : ":track");
        if (!batches.has(key)) batches.set(key, { material, particles: [], hud: hud2 });
        batches.get(key).particles.push({ particle, matrix });
      };
      const alive = /* @__PURE__ */ new Set();
      const palette = streakPaletteAt(time, chart, rules2, engine.streakEvents);
      for (const note of notes) {
        if (engine.deviceFeatures?.gameTileVfx === false) continue;
        const name = isSwitchHold(note) ? hasTailSwipe(note) ? "switch-hold-flick" : "switch-hold" : isHold(note) ? hasTailSwipe(note) ? "hold-flick" : "hold" : note.kind === "swipe" ? "flick" : "tap", group = this.groups.get(name);
        if (!group) continue;
        const pose = noteParticlePose(note, time, track2, chart, speed, rules2);
        if (!pose.visible) continue;
        if (isSwitchHold(note) && note.state === "holding" && (engine.autoplay || note.touching)) continue;
        const p = track2.point(pose.progress, pose.lane), dimensions = particleGroupDimensions(group, track2.laneWidth);
        const root = [1, 0, 0, 0, 0, p.ny, p.nz, 0, 0, -p.dy, -p.dz, 0, p.x, p.y, p.z, 1];
        let instances = this.instances.get(note.id);
        if (!instances) {
          instances = { systems: group.systems.map((key, i) => {
            const system = this.manifest.systems[key], emitter = new ParticleEmitter(system, this.seed ^ (note.id + 1) * 1013 + i * 7919);
            emitter.reset(time);
            return { system, emitter };
          }), colorState: new ParticleColorState(group.colorDefinition) };
          this.instances.set(note.id, instances);
        }
        alive.add(note.id);
        const emitting = intensity >= group.minimum;
        const defaultColor = sourceParticleColor(group.colorSource, chart, this.manifest.songColors, palette), alternateColor = sourceParticleColor(group.alternateColorSource, chart, this.manifest.songColors, palette);
        const color3 = instances.colorState.update(time, intensity, defaultColor, alternateColor, note.vfxColorOverride);
        const addition = additionalParticleSize(group.definition, intensity);
        for (const { system, emitter } of instances.systems) {
          const matrix = this.systemMatrix(system, root, { rootHeight: dimensions.rootHeight, transformScale: dimensions.scale, scaledSystems: group.systems });
          const localScale = system.transformChain.at(-1).scale.map((v) => v * dimensions.scale), baseMultiplier = system.data.InitialModule.startSize.scalar || 1;
          emitter.advance(time, matrix, { emitting, startColor: color3, localScale, sizeMultiplier: (baseMultiplier + addition) / baseMultiplier });
          for (const particle of emitter.particles(time, matrix)) add3(particle, matrix);
        }
      }
      for (const key of this.instances.keys()) if (!alive.has(key)) this.instances.delete(key);
      const viewportHeight = 768 * track2.height / track2.width, checkpoint = this.manifest.checkpoint;
      const burstSystem = this.manifest.systems["scene:41310"];
      for (const event of this.checkpointQueue.advance()) {
        const root = compose([(event.origin.x - track2.width / 2) * 768 / track2.width, (track2.height / 2 - event.origin.y) * 768 / track2.width, 0], [0, 0, 0, 1], [1, 1, 1]);
        this.bursts.push({ ...event, matrix: this.systemMatrix(burstSystem, root), start: time, emitter: null });
      }
      for (const index of engine.starHits) if (!this.seenStars.has(index)) {
        this.seenStars.add(index);
        const note = notes.find((n) => n.checkpoint === index);
        if (!note) continue;
        const pose = noteParticlePose(note, time, track2, chart, speed, rules2), origin = track2.screen(pose.progress, pose.lane);
        this.checkpointQueue.add({ index, origin });
      }
      this.bursts = this.bursts.filter((b) => time - b.start < 2 && time >= b.start);
      this.checkpointSprites = [];
      for (const burst of this.bursts) {
        const age = time - burst.start, particleStart = burst.start + (checkpoint?.particleStep.Delay ?? 0);
        this.checkpointSprites.push(...checkpointSpriteCommands(checkpoint, age, burst.origin, track2.width / 768));
        if (time < particleStart) continue;
        if (!burst.emitter) {
          burst.emitter = new ParticleEmitter(burstSystem, 8171 + burst.index * 97);
          burst.emitter.reset(particleStart);
          burst.emitter.advance(particleStart, burst.matrix);
        }
        burst.emitter.advance(time, burst.matrix, { emitting: false });
        for (const particle of burst.emitter.particles(time, burst.matrix)) add3(particle, burst.matrix, true);
      }
      for (const batch of [...batches.values()].sort((a, b) => (a.material.renderQueue ?? 3e3) - (b.material.renderQueue ?? 3e3))) this.renderBatch(batch, track2, viewportHeight);
      const gl = this.gl;
      gl.colorMask(true, true, true, true);
      gl.depthMask(true);
      gl.enable(gl.DEPTH_TEST);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    }
    renderBatch({ material, particles, hud: hud2, projection: customProjection, view: customView, cameraPos }, track2, viewportHeight) {
      const gl = this.gl, { program, u } = this.programs.get(material.shader), shader = this.manifest.shaders[material.shader];
      gl.useProgram(program);
      gl.uniform4fv(u("hlslcc_mtx4x4unity_ObjectToWorld[0]"), identityMatrix());
      const projection = customProjection || (hud2 ? new Float32Array([2 / 768, 0, 0, 0, 0, 2 / viewportHeight, 0, 0, 0, 0, -1e-4, 0, 0, 0, 0, 1]) : track2.vp);
      gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixVP[0]"), projection);
      gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixV[0]"), customView || track2.view);
      gl.uniform4f(u("_TrackBendData"), 1e8, 1e8, 1e8, 1e8);
      gl.uniform2f(u("_TrackBendDirection"), 0, 0);
      gl.uniform4fv(u("_TrackFadeData"), new Float32Array(track2.fadeUniform()));
      for (const [name, value] of Object.entries(material.floats)) gl.uniform1f(u(name), value);
      for (const [name, value] of Object.entries(material.colors)) gl.uniform4fv(u(name), new Float32Array(value));
      const tex = material.textures._MainTex;
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.textures.get(tex.texture));
      gl.uniform1i(u("_MainTex"), 0);
      gl.uniform4f(u("_MainTex_ST"), ...tex.scale, ...tex.offset);
      const positions = [], colors = [], uvs = [];
      for (const { particle: p, matrix } of particles) {
        const quad = particleQuad(p, matrix, cameraPos || (hud2 ? [0, 0, -1e3] : [0, 0, -10]));
        positions.push(...quad.positions);
        uvs.push(...quad.uvs);
        for (let i = 0; i < 6; i++) colors.push(...p.color);
      }
      uploadAttributes(gl, program, this.buffers, [["in_POSITION0", 3, positions], ["in_COLOR0", 4, colors], ["in_TEXCOORD0", 2, uvs]]);
      if (shader.renderState.zTest === 0) gl.disable(gl.DEPTH_TEST);
      else {
        gl.enable(gl.DEPTH_TEST);
        gl.depthFunc(gl.LEQUAL);
      }
      gl.depthMask(!!shader.renderState.zWrite);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE);
      const mask = shader.renderState.blend.colMask;
      gl.colorMask(!!(mask & 8), !!(mask & 4), !!(mask & 2), !!(mask & 1));
      gl.drawArrays(gl.TRIANGLES, 0, positions.length / 3);
    }
  };

  // TuneTown/Resources/RhythmReference/original-note-vfx.mjs
  var clamp9 = (v) => Math.min(1, Math.max(0, v));
  var ORIGINAL_NOTE_VFX = Object.freeze({ arrowDuration: 0.15000000596046448, arrowTravelMultiplier: 0.6000000238418579, laneStopFade: 0.4, laneChangeFade: 0.1, perfectPlusPulseEnabled: false });
  function configNoteEaseToNative(ease2) {
    return [1, 5, 6][ease2] ?? 5;
  }
  function nativeNoteEase(progress2, ease2 = 5) {
    const t = clamp9(progress2);
    if (ease2 === 5 || ease2 === "InQuad") return t * t;
    if (ease2 === 6 || ease2 === "OutQuad") return 1 - (1 - t) * (1 - t);
    if (ease2 === 1 || ease2 === "Linear") return t;
    throw new RangeError(`Unsupported note ease ${ease2}`);
  }
  var q = 0.7071067690849304;
  var DIRECTIONS = { 1: [0, 1], 2: [0, -1], 3: [-1, 0], 4: [1, 0], 5: [-q, q], 6: [q, q], 7: [q, -q], 8: [-q, -q], up: [0, 1], down: [0, -1], left: [-1, 0], right: [1, 0], "up-left": [-q, q], "up-right": [q, q], "down-right": [q, -q], "down-left": [-q, -q] };
  function sampleArrowHit({ time, hitTime, fullTrackWidth = 1, direction = 1, alphaMultiplier = 1 }) {
    const started = Number.isFinite(hitTime) && time >= hitTime;
    const raw = started ? clamp9((time - hitTime) / ORIGINAL_NOTE_VFX.arrowDuration) : 0;
    const progress2 = nativeNoteEase(raw, 6), d = DIRECTIONS[direction] || [0, 0];
    const travel = fullTrackWidth * ORIGINAL_NOTE_VFX.arrowTravelMultiplier * progress2;
    return { offset: [d[0] * travel, d[1] * travel], alpha: (1 - progress2) * alphaMultiplier, visible: !started || raw < 1, progress: progress2 };
  }
  function sampleNoteHit({ time, hitTime, kind = "tap", holding = false, stopTime, fadeOutTime = 0.30000001192092896, fadeOutEase = 5, alphaMultiplier = 1, tileHitAnimation = true, fullTrackWidth = 1, direction = 1 }) {
    const started = Number.isFinite(hitTime) && time >= hitTime;
    const hold = kind.includes("hold"), flick = kind.includes("flick") || kind.includes("swipe");
    const fadeTime = hold ? stopTime : hitTime;
    const fading = Number.isFinite(fadeTime) && time >= fadeTime;
    const raw = fading ? fadeOutTime > 0 ? clamp9((time - fadeTime) / fadeOutTime) : 1 : 0;
    const alpha = (fading ? 1 - nativeNoteEase(raw, fadeOutEase) : 1) * alphaMultiplier;
    const animated = tileHitAnimation || hold && flick;
    const white = started && (hold || !flick) && animated;
    const visible = animated ? !fading || raw < 1 : !started;
    return {
      alpha: visible ? alpha : 0,
      visible,
      hazeVisible: !started,
      solidColorOverride: white ? 1 : 0,
      materialType: white ? 5 : null,
      bodyColor: white ? [1, 1, 1, alpha] : null,
      scale: 1,
      arrow: flick ? sampleArrowHit({ time, hitTime: hold ? stopTime : hitTime, fullTrackWidth, direction, alphaMultiplier }) : null,
      // Holding retains white until DoHideAnimation; intermediate beat callback is empty.
      holding: hold && started && !fading && holding,
      perfectPlusPulseEnabled: false
    };
  }
  function createLaneFeedback() {
    return { active: false, fading: false, start: 0, end: 0, color: [1, 1, 1, 0], lane: 0 };
  }
  function startLaneFeedback(state2, { time, color: color3, lane = state2.lane, duration }) {
    state2.active = true;
    state2.fading = Number.isFinite(duration);
    state2.start = time;
    state2.end = state2.fading ? time + duration : Number.MAX_VALUE;
    state2.color = [...color3];
    state2.lane = lane;
    return state2;
  }
  function stopLaneFeedback(state2, time, duration = ORIGINAL_NOTE_VFX.laneStopFade) {
    if (state2.active) {
      state2.fading = true;
      state2.start = time;
      state2.end = time + duration;
    }
    return state2;
  }
  function sampleLaneFeedback(state2, time) {
    if (!state2.active || time < state2.start || time >= state2.end) {
      state2.active = false;
      return { visible: false, color: [...state2.color.slice(0, 3), 0], lane: state2.lane };
    }
    const alpha = state2.color[3] * (state2.fading ? 1 - (time - state2.start) / (state2.end - state2.start) : 1);
    return { visible: true, color: [...state2.color.slice(0, 3), alpha], lane: state2.lane };
  }

  // TuneTown/Resources/RhythmReference/native-background.mjs
  function backgroundBlend(time, chart, rules2, events) {
    const config = rules2.background, rows = config.streakVisuals[chart.difficultyId] || [];
    let from = 0, to = 0, start = -Infinity;
    const at = (t) => from + (to - from) * clamp3((t - start) / config.transitionSeconds) ** 2;
    for (const event of events) {
      if (event.time > time) break;
      const next = (rows[event.index]?.intensity ?? 0) >= config.changeAtIntensity ? 1 : 0;
      if (next !== to) {
        from = at(event.time);
        to = next;
        start = event.time;
      }
    }
    return at(time);
  }

  // TuneTown/Resources/RhythmReference/original-visualizer.mjs
  var rgba3 = (v) => Array.isArray(v) ? v : [...(v || "#FFFFFF").replace("#", "").match(/../g).map((x) => parseInt(x, 16) / 255), 1].slice(0, 4);
  var mix3 = (a, b, p) => a.map((v, i) => v + (b[i] - v) * p);
  var identity3 = () => compose([0, 0, 0], [0, 0, 0, 1], [1, 1, 1]);
  var transform2 = (m, p) => [0, 1, 2].map((r) => m[r] * p[0] + m[4 + r] * p[1] + m[8 + r] * p[2] + m[12 + r]);
  var component = (n, name) => n.components.find((c) => c.class === name)?.data;
  var normalizeEQGain = (db) => (db + 48) / 48;
  function resampleEQ(meters, entries, count, gainCurve) {
    if (!meters?.length || !entries?.length) return Array(count).fill(0);
    const rows = [...entries].sort((a, b) => a.order - b.order), sum = rows.reduce((a, r) => a + r.amountOfEQ, 0);
    if (!sum) return Array(count).fill(0);
    let position = 0;
    const centers = rows.map((r) => {
      const start = position;
      position += r.amountOfEQ / sum;
      return { position: (start + position) / 2, value: meters[entries.indexOf(r)] ?? 0 };
    });
    centers.unshift({ position: 0, value: centers[0].value });
    centers.push({ position: 1, value: centers.at(-1).value });
    return Array.from({ length: count }, (_, i) => {
      const x = (i + 0.5) / count, j = centers.findIndex((r) => r.position >= x), a = centers[Math.max(0, j - 1)], b = centers[j < 0 ? centers.length - 1 : j];
      const value = a.value + (b.value - a.value) * (a === b ? 0 : (x - a.position) / (b.position - a.position));
      return gainCurve?.keys?.length ? curveValue(gainCurve.keys, value) : value;
    });
  }
  function visualizerEQ(scene2, eq = {}) {
    const meters = eq.meters8 || eq.gainsDB?.map(normalizeEQGain);
    return {
      samples32: eq.samples32 || resampleEQ(meters, scene2.eqEntries, 32, scene2.gainToEQMap),
      // LateInjectStart registers eight bars; MusicEQChanged uses [0].
      value: eq.rawValues?.[0] ?? resampleEQ(meters, scene2.eqEntries, 8, scene2.gainToEQMap)[0]
    };
  }
  function frequencyScale(value, min = 0.8999999761581421, max = 1.2000000476837158) {
    return clamp3(min + (max - min) * value, min, max);
  }
  var frequencyRotation = (animationTime, value, baseSpeed = 15, extraAngle = 30) => animationTime * baseSpeed % 360 + extraAngle * value;
  function plasmaState(time, chart, rules2, events = [], duration = 0.75) {
    let enabled = false, start = -Infinity;
    const rows = rules2?.background?.streakVisuals?.[chart?.difficultyId] || [];
    let previousIntensity = 0;
    for (const event of events) {
      if (event.time > time) break;
      const intensity = rows[event.index]?.intensity ?? 0;
      if (intensity === previousIntensity) continue;
      enabled = intensity >= 3;
      start = event.time;
      previousIntensity = intensity;
    }
    return { enabled, tintAlpha: enabled ? 1 - clamp3((time - start) / duration) : 1 };
  }
  function equalizerMesh(samples, settings, sprite, colorA, colorB, fadeStart = 0.30000001192092896, count = 32) {
    const vertices = [], uv = [], indices = [], colors = [];
    const width = settings.widthPerBar, base = width * settings.minHeightRatio;
    const naturalHeight = width * sprite.rect[1] / sprite.rect[0], bottom = sprite.border[1] / sprite.rect[1] * naturalHeight, top = sprite.border[3] / sprite.rect[1] * naturalHeight;
    for (let i = 0; i < count; i++) {
      const sample = samples?.length ? samples[i % samples.length] : 0, height = base + (settings.maxHeight - base) * sample ** (Math.max(0, settings.test) + 1), x = i * (width + settings.barSpacing);
      let bh = bottom, th = top;
      if (height < bottom + top) {
        bh = height * (sprite.border[1] / sprite.border[3]);
        th = height * (sprite.border[3] / sprite.border[1]);
      }
      const ys = [-height / 2, -height / 2 + bh, height / 2 - th, height / 2], vs = [0, sprite.border[1] / sprite.rect[1], 1 - sprite.border[3] / sprite.rect[1], 1];
      const p = i / (count - 1), rgb = mix3(colorA, colorB, p), color3 = [...rgb.slice(0, 3), 1 - clamp3((p - fadeStart) / (1 - fadeStart))];
      for (let slice = 0; slice < 3; slice++) {
        const o = vertices.length;
        vertices.push([x, ys[slice], 0], [x, ys[slice + 1], 0], [x + width, ys[slice + 1], 0], [x + width, ys[slice], 0]);
        uv.push([0, vs[slice]], [0, vs[slice + 1]], [1, vs[slice + 1]], [1, vs[slice]]);
        indices.push(o, o + 1, o + 2, o, o + 2, o + 3);
        colors.push(...Array.from({ length: 4 }, () => [...color3]));
      }
    }
    return { vertices, uv, indices, colors };
  }
  var OriginalVisualizer = class {
    constructor(scene2) {
      if (scene2) this.initialize(scene2);
    }
    initialize(scene2) {
      this.scene = scene2;
      this.ready = true;
      return this;
    }
    async load() {
      return this.initialize(await (await fetch("assets/visuals/visualizer/scene.json")).json());
    }
    get supported() {
      return {
        speaker: true,
        deluxeRim: true,
        straightEQ: true,
        frequencyScale: true,
        frequencyRotation: true,
        plasmaShader: true,
        originalWwiseMeters: false,
        syntheticBeatPulses: false,
        bassThresholdPool: false,
        dormantBassScene: true
      };
    }
    /** All vertices are Logo-local Unity units; runtime HUD root position/scale
     * is deliberately left to the shared background renderer. Material metadata
     * is retained in sourceMaterial. Only Plasma requires customShader.
     */
    commands(time, options = {}) {
      if (!this.ready) return [];
      const { chart, rules: rules2, streakEvents = [], eq = {}, deluxe = false, equalizersActive = true, eqProcessingEnabled = true, animateFascinator = true, animationTime = time } = options;
      const scene2 = this.scene, audio = visualizerEQ(scene2, eq), events = streakEvents;
      const stageBlend = chart && rules2 ? backgroundBlend(time, chart, rules2, events) : 0;
      const song = scene2.songColors?.[chart?.source?.songId ?? chart?.id] || {}, base = rgba3(options.songBaseColor || song.base || chart?.color), dark = rgba3(options.songDarkColor || song.dark || "#000000");
      const intensity = 1 - stageBlend, colorA = mix3([1, 1, 1, 1], base, intensity), colorB = mix3([1, 1, 1, 1], dark, intensity);
      const speaker = options.speakerColor || (chart && rules2 ? streakPaletteAt(time, chart, rules2, events).speaker : void 0);
      const nodes = scene2.nodes.map((n) => ({ ...n, position: [...n.position], rotation: [...n.rotation], scale: [...n.scale], color: [...n.color || [1, 1, 1, 1]] }));
      const draws = [];
      for (const n of nodes) {
        if (n.parent < 0) {
          n.matrix = identity3();
          n.visible = true;
          continue;
        }
        const scaler = component(n, "VisualizerFrequencyScaler"), rotator = component(n, "VisualizerFrequencyRotator");
        if (scaler && eqProcessingEnabled && animateFascinator) {
          const s = frequencyScale(audio.value, scaler.minScale, scaler.maxScale);
          n.scale[0] *= s;
          n.scale[1] *= s;
        }
        if (rotator) {
          const angle = frequencyRotation(animationTime, eqProcessingEnabled && animateFascinator ? audio.value : 0, rotator.baseRotationSpeed, rotator.visualiserExtraAngle) * Math.PI / 360;
          n.rotation = [0, 0, Math.sin(angle), Math.cos(angle)];
        }
        n.matrix = multiply(nodes[n.parent].matrix, compose(n.position, n.rotation, n.scale));
        n.visible = nodes[n.parent].visible && n.active;
        if (!n.visible || !n.enabled || n.id === 534 && !deluxe) continue;
        const sourceMaterial = scene2.materials[n.materials?.[0]], order = sourceMaterial?.renderQueue ?? 3e3;
        const common = { name: n.path, node: n.id, sourceMaterial, order, depth: n.matrix[14], blend: sourceMaterial?.shader.includes("Additive") ? "additive" : "alpha" };
        if (n.mesh && component(n, "PlasmaVortexVfx")) {
          const plasma = plasmaState(time, chart, rules2, events, scene2.plasmaFadeSeconds), alpha = options.plasmaAlpha ?? plasma.tintAlpha;
          if (options.plasmaActive === false || options.plasmaAlpha === void 0 && !plasma.enabled) continue;
          const mesh = scene2.meshes[n.mesh], tint = rgba3(options.plasmaTint || chart?.streakColors?.at(-1)?.glow || song.dark || "#FFFFFF");
          draws.push({
            ...common,
            vertices: mesh.vertices.map((v) => transform2(n.matrix, v)),
            uv: mesh.uv,
            indices: mesh.indices,
            colors: mesh.vertices.map(() => [1, 1, 1, 1]),
            material: sourceMaterial,
            customShader: sourceMaterial.shaderSource,
            blend: "additive",
            premultiplied: true,
            uniforms: { _Time: [animationTime / 20, animationTime, animationTime * 2, animationTime * 3], _Tint: [...tint.slice(0, 3), alpha] }
          });
          continue;
        }
        const equalizer = component(n, "StraightEqualizer");
        if (equalizer) {
          if (!equalizersActive) continue;
          const sprite2 = scene2.sprites[n.equalizerSprite], mesh = equalizerMesh(eqProcessingEnabled ? audio.samples32 : null, equalizer, sprite2, colorA, colorB, scene2.eqBarFadeStart, scene2.eqBarCount);
          draws.push({ ...common, ...mesh, texture: n.equalizerSprite, url: sprite2.url, vertices: mesh.vertices.map((v) => transform2(n.matrix, v)) });
          continue;
        }
        if (!n.sprite) continue;
        const sprite = scene2.sprites[n.sprite], [w, h] = sprite.size, [px, py] = sprite.pivot, uv = [[0, 0], [0, 1], [1, 1], [1, 0]];
        if (n.id === scene2.speakerNode && speaker) n.color = rgba3(speaker);
        let colors = uv.map(() => [...n.color]);
        if (sourceMaterial?.shader === "Flamingo/GradientUnlit") {
          const rect = sprite.sourceUVRect || [0, 0, 1, 1];
          colors = uv.map((p) => mix3(colorA, colorB, rect[1] + p[1] * rect[3]).map((v, i) => v * n.color[i]));
        }
        if (!colors.some((c) => c[3] > 1e-3)) continue;
        const vertices = [[-w * px, -h * py, 0], [-w * px, h * (1 - py), 0], [w * (1 - px), h * (1 - py), 0], [w * (1 - px), -h * py, 0]].map((p) => transform2(n.matrix, p));
        draws.push({
          ...common,
          vertices,
          uv,
          indices: [0, 1, 2, 0, 2, 3],
          colors,
          texture: n.sprite,
          url: sprite.url,
          ...sourceMaterial?.shader === "Flamingo/GradientUnlit" ? {
            // Preserve original fragment premultiplication. The original vertex
            // gradient is already evaluated using atlas V above; white uniforms
            // avoid evaluating it again with the cropped sprite's normalized V.
            material: sourceMaterial,
            uniforms: { _TopColor: [1, 1, 1, 1], _BottomColor: [1, 1, 1, 1] },
            premultiplied: true
          } : { premultiplied: false }
        });
      }
      return draws.sort((a, b) => a.order - b.order || b.depth - a.depth);
    }
  };

  // TuneTown/Resources/RhythmReference/native-device-vfx.mjs
  var identity4 = () => compose([0, 0, 0], [0, 0, 0, 1], [1, 1, 1]);
  var rgba4 = (v) => Array.isArray(v) ? v : [...(v || "#FFFFFF").replace("#", "").match(/../g).map((c) => parseInt(c, 16) / 255), 1].slice(0, 4);
  var byte = (v) => Math.round(clamp3(v) * 255);
  var component2 = (n, name) => n.components.find((c) => c.class === name)?.data;
  function backgroundDeviceState(alpha, { deluxe = false, profile = {} } = {}) {
    const waves = profile.gameLowPolyWaves ?? profile.GameLowPolyWaves ?? true;
    const liquid = deluxe && (profile.liquidGradient ?? profile.LiquidGradient ?? true);
    return {
      defaultGradient: alpha > 0,
      defaultAlpha: alpha,
      lowPolyWaves: waves && (!deluxe || alpha > 0),
      liquidGradient: alpha < 1 && liquid,
      songGradient: alpha < 1 && !liquid,
      songAlpha: 1 - alpha,
      liquidSupported: liquid
    };
  }
  function gradientAt(gradient, time) {
    function value(keys, read2, fallback) {
      if (!keys?.length) return fallback;
      const b = keys.find((k) => k.time >= time) || keys.at(-1), i = keys.indexOf(b), a = keys[Math.max(0, i - 1)], p = a === b ? 0 : clamp3((time - a.time) / (b.time - a.time));
      const av = read2(a), bv = read2(b);
      return Array.isArray(av) ? av.map((v, i2) => v + (bv[i2] - v) * p) : av + (bv - av) * p;
    }
    return [...value(gradient.colors, (k) => rgba4(k.color).slice(0, 3), [1, 1, 1]), value(gradient.alphas, (k) => k.alpha, 1)];
  }
  function gradientTexture(gradient, key = "device-vfx-gradient") {
    return {
      key,
      width: 32,
      height: 1,
      data: Uint8Array.from(Array.from({ length: 32 }, (_, i) => gradientAt(gradient, i / 31).map(byte)).flat()),
      filterMode: 1,
      wrapU: 1,
      wrapV: 1
    };
  }
  function radialGradientMesh(width, height, center, gradient, horizontalSegments = 5) {
    const vertices = [], uv = [], colors = [], indices = [], w = width / 2, h = height / 2;
    const cx = width * center[0] - w, cy = height * center[1] - h, radius = Math.hypot(Math.max(width * center[0], width * (1 - center[0])), Math.max(height * center[1], height * (1 - center[1])));
    const times2 = [.../* @__PURE__ */ new Set([...gradient.colors.map((k) => k.time), ...gradient.alphas.map((k) => k.time)])].sort((a, b) => a - b);
    const add3 = (x, y, color3) => {
      const i = vertices.length;
      vertices.push([x, y, 0]);
      uv.push([clamp3((x + w) / width), clamp3((y + h) / height)]);
      colors.push(color3.map((v) => byte(v) / 255));
      return i;
    };
    add3(cx, cy, gradientAt(gradient, times2[0] ?? 0));
    const perimeter = [[-w, h]], nx = horizontalSegments, ny = Math.trunc(height / width * nx);
    for (let i = 1; i <= nx; i++) perimeter.push([width * i / nx - w, h]);
    for (let i = 1; i <= ny; i++) perimeter.push([w, height - height * i / ny - h]);
    for (let i = 1; i <= nx; i++) perimeter.push([width - width * i / nx - w, -h]);
    for (let i = 1; i < ny; i++) perimeter.push([-w, height * i / ny - h]);
    const spokes = perimeter.map(([x, y]) => {
      const dx = x - cx, dy = y - cy, distance = Math.hypot(dx, dy), result = [];
      for (let j = 1; j < times2.length; j++) {
        if (distance <= radius * times2[j]) {
          result.push(add3(x, y, gradientAt(gradient, radius > 0 ? distance / radius : 0)));
          break;
        }
        const p = radius * times2[j] / distance;
        result.push(add3(cx + dx * p, cy + dy * p, gradientAt(gradient, times2[j])));
      }
      return result;
    });
    for (let ray = 0; ray < spokes.length; ray++) {
      const previous = spokes[ray], current = spokes[(ray + 1) % spokes.length];
      if (!previous.length || !current.length) continue;
      for (let i = 0; i < Math.max(previous.length, current.length); i++) {
        const p = Math.min(i, previous.length - 1), c = Math.min(i, current.length - 1);
        if (i === 0) indices.push(0, previous[p], current[c]);
        else if (previous.length <= i) indices.push(current[i], current[i - 1], previous[p]);
        else {
          indices.push(previous[i - 1], previous[i], current[c]);
          if (i < current.length) indices.push(current[i], current[i - 1], previous[p - 1]);
        }
      }
    }
    return { vertices, uv, colors, indices };
  }
  function inverseAffine(m) {
    const a = m[0], b = m[4], c = m[8], d = m[1], e = m[5], f5 = m[9], g = m[2], h = m[6], i = m[10], det = a * (e * i - f5 * h) - b * (d * i - f5 * g) + c * (d * h - e * g);
    const r = [(e * i - f5 * h) / det, (f5 * g - d * i) / det, (d * h - e * g) / det, 0, (c * h - b * i) / det, (a * i - c * g) / det, (b * g - a * h) / det, 0, (b * f5 - c * e) / det, (c * d - a * f5) / det, (a * e - b * d) / det, 0, 0, 0, 0, 1];
    for (let j = 0; j < 3; j++) r[12 + j] = -(r[j] * m[12] + r[4 + j] * m[13] + r[8 + j] * m[14]);
    return r;
  }
  function deviceCamera(camera, width, height) {
    let world = identity4();
    for (const t of [...camera.transformChain].reverse()) world = multiply(world, compose(t.position, t.rotation, t.scale));
    const aspect = width / height, n = camera.near, f5 = camera.far;
    let projection;
    if (camera.orthographic) {
      const y = camera.orthographicSize;
      projection = [1 / (y * aspect), 0, 0, 0, 0, 1 / y, 0, 0, 0, 0, 2 / (f5 - n), 0, 0, 0, -(f5 + n) / (f5 - n), 1];
    } else {
      const q2 = 1 / Math.tan(camera.fieldOfView * Math.PI / 360);
      projection = [q2 / aspect, 0, 0, 0, 0, q2, 0, 0, 0, 0, (f5 + n) / (f5 - n), 1, 0, 0, -2 * f5 * n / (f5 - n), 0];
    }
    return { vp: multiply(projection, inverseAffine(world)), cameraPos: [world[12], world[13], world[14]], world };
  }
  var queue = (m) => m.renderQueue >= 0 ? m.renderQueue : m.shaderTags.QUEUE === "Transparent" ? 3e3 : 2e3;
  var whiteGradient = { colors: [{ time: 0, color: "#FFFFFF" }, { time: 1, color: "#FFFFFF" }], alphas: [{ time: 0, alpha: 0 }, { time: 1, alpha: 0 }] };
  var NativeDeviceVFX = class {
    constructor(scene2) {
      if (scene2) this.initialize(scene2);
    }
    initialize(scene2) {
      this.scene = scene2;
      this.ready = true;
      this.meshCache = /* @__PURE__ */ new Map();
      return this;
    }
    async load() {
      return this.initialize(await (await fetch("assets/visuals/device-vfx/scene.json")).json());
    }
    commands(time, { width, height, chart, rules: rules2, engine, profile = {}, deluxe = false, animationTime = time, alpha, useDeluxeGoldSkin, camera: cameraOverride } = {}) {
      if (!this.ready) return [];
      const scene2 = this.scene, camera = cameraOverride || scene2.camera, cam = deviceCamera(camera, width, height), events = engine?.streakEvents || [];
      const defaultAlpha = alpha ?? 1 - backgroundBlend(time, chart, rules2, events), state2 = backgroundDeviceState(defaultAlpha, { deluxe, profile });
      const componentBG = component2(scene2.nodes[0], "RhythmGameSceneBG"), rawBlack = componentBG.blackBackgroundGrad;
      const black = {
        colors: Array.from({ length: rawBlack.m_NumColorKeys }, (_, i) => ({ time: rawBlack["ctime" + i] / 65535, color: ["r", "g", "b"].map((k) => byte(rawBlack["key" + i][k])) })),
        alphas: Array.from({ length: rawBlack.m_NumAlphaKeys }, (_, i) => ({ time: rawBlack["atime" + i] / 65535, alpha: rawBlack["key" + i].a }))
      };
      black.colors = black.colors.map((k) => ({ ...k, color: [...k.color.map((v) => v / 255), 1] }));
      const goldSkin = useDeluxeGoldSkin ?? (deluxe && scene2.deluxeGoldSkinEnabled);
      const defaultGradient = goldSkin ? black : rules2.background.defaultGradient, songGradient = chart.backgroundGradient;
      const root = scene2.nodes[0], rootMatrix = compose(root.position, root.rotation, root.scale), depth = root.position[2] - cam.cameraPos[2];
      const viewHeight = camera.orthographic ? camera.orthographicSize * 2 : Math.tan(camera.fieldOfView * Math.PI / 360) * depth * 2, viewWidth = viewHeight * width / height;
      const matrices = scene2.nodes.map((n, i) => i === 0 ? rootMatrix : multiply(rootMatrix, compose(n.position, n.rotation, n.scale))), draws = [];
      for (let i = 1; i < scene2.nodes.length; i++) {
        const n = scene2.nodes[i];
        let active = false, gradient, mesh, textureDefinition, textureBindings, uniforms = { _Time: [animationTime / 20, animationTime, animationTime * 2, animationTime * 3] };
        if (n.id === 241) {
          active = state2.defaultGradient;
          gradient = defaultGradient;
          uniforms._Alpha = state2.defaultAlpha;
        }
        if (n.id === 243) {
          active = state2.songGradient;
          gradient = songGradient;
          uniforms._Alpha = state2.songAlpha;
        }
        if (n.id === 594) {
          active = state2.liquidGradient;
          gradient = whiteGradient;
          uniforms._Alpha = state2.songAlpha;
          textureDefinition = gradientTexture(songGradient, "device-vfx-gradient-" + chart.id);
          textureBindings = { _MainTex: { texture: textureDefinition.key, scale: scene2.materials[n.materials[0]].textures._MainTex.scale, offset: [0, 0] } };
        }
        if (n.id === 439) active = state2.lowPolyWaves;
        if (!active) continue;
        if (gradient) {
          const key = JSON.stringify([viewWidth, viewHeight, rules2.hudCircleCenterYFraction, gradient]);
          mesh = this.meshCache.get(key);
          if (!mesh) {
            mesh = radialGradientMesh(viewWidth, viewHeight, [0.5, rules2.hudCircleCenterYFraction], gradient);
            this.meshCache.set(key, mesh);
          }
        } else mesh = scene2.meshes[n.mesh];
        const material = scene2.materials[n.materials[0]], objectToWorld = matrices[i], worldToObject = inverseAffine(objectToWorld);
        if (n.id === 439) uniforms._ScrollSpeed = material.colors._ScrollSpeed.slice(0, 2);
        draws.push({
          name: n.name,
          node: n.id,
          vertices: mesh.vertices,
          uv: mesh.uv?.length ? mesh.uv : mesh.vertices.map(() => [0, 0]),
          uv1: mesh.uv1,
          uv2: mesh.uv2,
          normals: mesh.normals,
          colors: mesh.colors?.length ? mesh.colors.map((c) => c.some((v) => v > 1) ? c.map((v) => v / 255) : c) : mesh.vertices.map(() => [1, 1, 1, 1]),
          indices: mesh.indices,
          material,
          uniforms,
          textureDefinition,
          textureBindings,
          objectToWorld,
          worldToObject,
          vp: cam.vp,
          cameraPos: cam.cameraPos,
          renderState: material.renderState,
          blendState: material.blendState,
          order: queue(material),
          coordinateSystem: "UnityWorld"
        });
      }
      return draws.sort((a, b) => a.order - b.order);
    }
  };

  // TuneTown/Resources/RhythmReference/native-effect-render-state.mjs
  var effectMaterial = (command, fallback) => command.material || command.sourceMaterial || fallback;
  function effectRenderQueue(material) {
    if (material?.renderQueue >= 0) return material.renderQueue;
    const tag = material?.shaderTags?.QUEUE || "Geometry", match = /^(Background|Geometry|AlphaTest|Transparent|Overlay)\s*([+-]\s*\d+)?$/i.exec(tag);
    if (!match) return 2e3;
    return { background: 1e3, geometry: 2e3, alphatest: 2450, transparent: 3e3, overlay: 4e3 }[match[1].toLowerCase()] + Number((match[2] || "0").replace(/\s/g, ""));
  }
  function effectCommandDepth(command, defaultVP) {
    const points = command.vertices;
    if (!points?.length) return 0;
    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (const p of points) for (let i = 0; i < 3; i++) {
      min[i] = Math.min(min[i], p[i] || 0);
      max[i] = Math.max(max[i], p[i] || 0);
    }
    let center = min.map((v, i) => (v + max[i]) / 2).concat(1);
    for (const matrix of [command.objectToWorld, command.vp || defaultVP]) if (matrix) center = [0, 1, 2, 3].map((r) => matrix[r] * center[0] + matrix[4 + r] * center[1] + matrix[8 + r] * center[2] + matrix[12 + r] * center[3]);
    return center[3] !== 0 ? center[2] / center[3] : center[2];
  }
  function sortEffectCommands(commands, defaultVP, fallback) {
    return commands.map((command, index) => ({ command, index, queue: effectRenderQueue(effectMaterial(command, fallback)), depth: effectCommandDepth(command, defaultVP) })).sort((a, b) => a.queue - b.queue || (a.queue > 2500 ? b.depth - a.depth : a.depth - b.depth) || a.index - b.index).map((row) => row.command);
  }
  function applyEffectRenderState(gl, command, material) {
    const state2 = command.renderState || material?.renderState, blend2 = command.blendState || material?.blendState;
    const values = [gl.ZERO, gl.ONE, gl.DST_COLOR, gl.SRC_COLOR, gl.ONE_MINUS_DST_COLOR, gl.SRC_ALPHA, gl.ONE_MINUS_SRC_COLOR, gl.DST_ALPHA, gl.ONE_MINUS_DST_ALPHA, gl.SRC_ALPHA_SATURATE, gl.ONE_MINUS_SRC_ALPHA];
    if (blend2) {
      gl.blendFuncSeparate(values[blend2.srcBlend], values[blend2.destBlend], values[blend2.srcBlendAlpha], values[blend2.destBlendAlpha]);
      const operations = [gl.FUNC_ADD, gl.FUNC_SUBTRACT, gl.FUNC_REVERSE_SUBTRACT];
      gl.blendEquationSeparate(operations[blend2.blendOp ?? 0], operations[blend2.blendOpAlpha ?? 0]);
    } else {
      gl.blendFunc(command.premultiplied ? gl.ONE : gl.SRC_ALPHA, command.blend === "additive" ? gl.ONE : gl.ONE_MINUS_SRC_ALPHA);
      gl.blendEquationSeparate(gl.FUNC_ADD, gl.FUNC_ADD);
    }
    const mask = blend2?.colMask ?? 15;
    gl.colorMask(!!(mask & 8), !!(mask & 4), !!(mask & 2), !!(mask & 1));
    if (state2?.zTest) {
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc([gl.ALWAYS, gl.NEVER, gl.LESS, gl.EQUAL, gl.LEQUAL, gl.GREATER, gl.NOTEQUAL, gl.GEQUAL, gl.ALWAYS][state2.zTest]);
    } else gl.disable(gl.DEPTH_TEST);
    gl.depthMask(!!state2?.zWrite);
    if (state2?.culling) {
      gl.enable(gl.CULL_FACE);
      gl.frontFace(gl.CW);
      gl.cullFace(state2.culling === 1 ? gl.FRONT : gl.BACK);
    } else gl.disable(gl.CULL_FACE);
  }

  // TuneTown/Resources/RhythmReference/original-effects-renderer.mjs
  function visualizerProjection(width, height, rules2, speakerSize) {
    const s = height * rules2.hudCircleHeightFraction / speakerSize[1], center = 2 * rules2.hudCircleCenterYFraction - 1;
    const near = 0.10000000149011612, far = 2e3;
    return new Float32Array([2 * s / width, 0, 0, 0, 0, 2 * s / height, 0, 0, 0, 0, 2 / (far - near), 0, 0, center, (20 - far - near) / (far - near), 1]);
  }
  var OriginalEffectsRenderer = class {
    constructor(gl) {
      this.gl = gl;
      this.effects = new OriginalEffects();
      this.visualizer = new OriginalVisualizer();
      this.deviceVFX = new NativeDeviceVFX();
      this.programs = /* @__PURE__ */ new Map();
      this.buffers = [];
      this.dynamicTextures = /* @__PURE__ */ new Map();
    }
    async load() {
      await Promise.all([this.effects.load(), this.visualizer.load(), this.deviceVFX.load()]);
      const scenes = [this.effects.scene, this.visualizer.scene, this.deviceVFX.scene];
      const textures = {};
      for (const scene2 of scenes) {
        for (const [key, d] of Object.entries({ ...scene2.textures, ...scene2.sprites })) {
          textures[key] = d;
          textures[d.url] = d;
        }
      }
      this.textures = await loadTextures(this.gl, textures);
      for (const scene2 of scenes) for (const material of Object.values(scene2.materials || {})) {
        const source = material.shaderSource;
        if (!source) continue;
        const key = source.vertex;
        if (!this.programs.has(key)) {
          const program = await loadProgram(this.gl, source.vertex, source.fragment), types = /* @__PURE__ */ new Map();
          for (let i = 0; i < this.gl.getProgramParameter(program, this.gl.ACTIVE_UNIFORMS); i++) {
            const a = this.gl.getActiveUniform(program, i);
            types.set(a.name.replace(/\[0\]$/, ""), a.type);
          }
          this.programs.set(key, { program, u: uniformLocations(this.gl, program), types });
        }
      }
      this.spriteMaterial = Object.values(this.effects.scene.materials)[0];
      const gl = this.gl;
      this.white = gl.createTexture();
      gl.bindTexture(gl.TEXTURE_2D, this.white);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([255, 255, 255, 255]));
      this.ready = true;
    }
    draw(time, chart, rules2, engine, width, height) {
      if (!this.ready) return;
      if (this.engine !== engine) {
        this.engine = engine;
        this.animationEpoch = performance.now();
      }
      const animationTime = engine.animationTime ?? (performance.now() - this.animationEpoch) / 1e3;
      const gl = this.gl, vp = visualizerProjection(width, height, rules2, this.effects.scene.speakerSize);
      const profile = engine.deviceFeatures || {}, commands = [...this.deviceVFX.commands(time, { width, height, chart, rules: rules2, engine, profile, deluxe: chart.deluxe, animationTime }), ...this.visualizer.commands(time, { chart, rules: rules2, streakEvents: engine.streakEvents, eq: engine.visualizerEQ, deluxe: chart.deluxe, animationTime, equalizersActive: profile.gameHudEqualizers !== false }), ...profile.whizzbangsEnabled === false ? [] : this.effects.commands(time, chart, rules2, engine)];
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      gl.enable(gl.BLEND);
      gl.colorMask(true, true, true, true);
      for (const cmd of sortEffectCommands(commands, vp, this.spriteMaterial)) {
        const material = effectMaterial(cmd, this.spriteMaterial), source = material.shaderSource || cmd.customShader, entry = this.programs.get(source?.vertex);
        if (!entry || !cmd.vertices?.length) continue;
        const { program, u, types } = entry;
        gl.useProgram(program);
        gl.uniform4fv(u("hlslcc_mtx4x4unity_ObjectToWorld[0]"), cmd.objectToWorld || identityMatrix());
        gl.uniform4fv(u("hlslcc_mtx4x4unity_WorldToObject[0]"), cmd.worldToObject || identityMatrix());
        gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixVP[0]"), cmd.vp || vp);
        gl.uniform3fv(u("_WorldSpaceCameraPos"), cmd.cameraPos || [0, 0, -10]);
        gl.uniform4f(u("_Time"), time / 20, time, time * 2, time * 3);
        const set = (name, value) => {
          if (!types.has(name)) return;
          const type = types.get(name), v = Array.isArray(value) ? value : value && typeof value === "object" ? ["r", "g", "b", "a"].map((k) => value[k]) : value, n = type === gl.FLOAT_VEC2 ? 2 : type === gl.FLOAT_VEC3 ? 3 : type === gl.FLOAT_VEC4 ? 4 : 1;
          if (n > 1) gl["uniform" + n + "fv"](u(name), v.slice(0, n));
          else if (type === gl.BOOL || type === gl.INT) gl.uniform1i(u(name), v);
          else gl.uniform1f(u(name), v);
        };
        if (material.shader === "Sprites/Default") {
          set("_Flip", [1, 1]);
          set("_RendererColor", [1, 1, 1, 1]);
          set("_Color", [1, 1, 1, 1]);
        }
        for (const [name, value] of Object.entries(material.floats || {})) set(name, value);
        for (const [name, value] of Object.entries({ ...material.colors, ...cmd.uniforms })) {
          set(name, value);
        }
        let slot = 0;
        if (cmd.textureDefinition && !this.dynamicTextures.has(cmd.textureDefinition.key)) {
          const d = cmd.textureDefinition, texture = gl.createTexture();
          gl.activeTexture(gl.TEXTURE0);
          gl.bindTexture(gl.TEXTURE_2D, texture);
          gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, d.width, d.height, 0, gl.RGBA, gl.UNSIGNED_BYTE, d.data);
          for (const [p, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, p, v);
          this.dynamicTextures.set(d.key, texture);
        }
        const bindings = { ...material.textures, ...cmd.textureBindings };
        if (!Object.keys(bindings).length) bindings._MainTex = { texture: cmd.url };
        for (const [name, binding] of Object.entries(bindings)) {
          gl.activeTexture(gl.TEXTURE0 + slot);
          gl.bindTexture(gl.TEXTURE_2D, this.dynamicTextures.get(binding.texture) || this.textures.get(binding.texture) || this.textures.get(cmd.url) || this.white);
          gl.uniform1i(u(name), slot++);
          gl.uniform4fv(u(name + "_ST"), [...binding.scale || [1, 1], ...binding.offset || [0, 0]]);
        }
        if (!cmd.colors) cmd.colors = cmd.vertices.map(() => [1, 1, 1, 1]);
        const indices = cmd.indices || cmd.vertices.map((_, i) => i), expand = (data) => indices.flatMap((i) => data[i]);
        const attributes = [["in_POSITION0", 3, expand(cmd.vertices)], ["in_TEXCOORD0", 2, expand(cmd.uv)], ["in_COLOR0", 4, expand(cmd.colors)]];
        for (const [name, data] of [["in_TEXCOORD1", cmd.uv1], ["in_TEXCOORD2", cmd.uv2], ["in_NORMAL0", cmd.normals]]) if (data?.length) attributes.push([name, data[0].length, expand(data)]);
        uploadAttributes(gl, program, this.buffers, attributes);
        applyEffectRenderState(gl, cmd, material);
        gl.drawArrays(gl.TRIANGLES, 0, indices.length);
      }
      gl.colorMask(true, true, true, true);
      gl.depthMask(true);
      gl.clear(gl.DEPTH_BUFFER_BIT);
      gl.depthFunc(gl.LEQUAL);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.disable(gl.CULL_FACE);
      gl.frontFace(gl.CCW);
      gl.enable(gl.DEPTH_TEST);
    }
  };

  // TuneTown/Resources/RhythmReference/original-hud-vfx.mjs
  function multiplyHUDTransforms(a, b) {
    return [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3], a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]];
  }
  function hudRectTransform(rect, parent, { position = rect.m_AnchoredPosition, scale: scale2 = rect.m_LocalScale } = {}) {
    const min = rect.m_AnchorMin, max = rect.m_AnchorMax, pivot = rect.m_Pivot, delta = rect.m_SizeDelta;
    const width = parent.width * (max.x - min.x) + delta.x, height = parent.height * (max.y - min.y) + delta.y;
    const x = parent.width * (min.x + (max.x - min.x) * pivot.x - parent.pivot[0]) + position.x, y = parent.height * (min.y + (max.y - min.y) * pivot.y - parent.pivot[1]) + position.y;
    const q2 = rect.m_LocalRotation, rotation = q2 ? Math.atan2(2 * (q2.w * q2.z + q2.x * q2.y), 1 - 2 * (q2.y * q2.y + q2.z * q2.z)) : 0, c = Math.cos(rotation), s = Math.sin(rotation);
    return { width, height, pivot: [pivot.x, pivot.y], transform: multiplyHUDTransforms(parent.transform, [c * scale2.x, s * scale2.x, -s * scale2.y, c * scale2.y, x, y]), rotation: (parent.rotation || 0) + rotation, scale: [(parent.scale?.[0] ?? 1) * scale2.x, (parent.scale?.[1] ?? 1) * scale2.y] };
  }
  function hierarchyImages(root, width, value = (_path, _key, fallback) => fallback, rootScale = 1) {
    const images = [], parent = { width, height: 125.60000610351562, pivot: [0.5, 0.5], transform: [1, 0, 0, 1, width / 2, 50], scale: [1, 1], rotation: 0 };
    function walk2(node, path, parent2, isRoot = false) {
      if (!node.active) return;
      const rect = node.components.find((c) => c.type === "RectTransform")?.data;
      if (!rect) return;
      const position = { x: value(path, "m_AnchoredPosition.x", rect.m_AnchoredPosition.x), y: value(path, "m_AnchoredPosition.y", rect.m_AnchoredPosition.y) };
      const scale2 = { ...rect.m_LocalScale };
      if (isRoot) {
        scale2.x *= rootScale;
        scale2.y *= rootScale;
      }
      const box = hudRectTransform(rect, parent2, { position, scale: scale2 }), image = node.components.find((c) => c.type === "Image")?.data;
      if (image?.m_Enabled !== 0 && image) {
        const materialId = image.m_Material?.m_PathID || 0;
        images.push({ ...box, blend: materialId === 43 ? "lighter" : "source-over", materialId, name: node.name, sprite: String(image.m_Sprite.m_PathID), x: box.transform[4], y: box.transform[5], color: [image.m_Color.r, image.m_Color.g, image.m_Color.b, image.m_Color.a] });
      }
      for (const child of node.children) walk2(child, path ? path + "/" + child.name : child.name, box);
    }
    walk2(root, "", parent, true);
    return images;
  }
  function sampleBestAnimation(manifest, age, width = 720) {
    const clip = manifest.clips["765"], curves = clip.m_FloatCurves;
    const value = (path, attribute, fallback) => {
      const c = curves.find((c2) => c2.path === path && c2.attribute === attribute);
      return c ? curveValue(c.curve.m_Curve, age) : fallback;
    };
    const end = Math.max(...curves.flatMap((c) => c.curve.m_Curve.map((k) => k.time)));
    const images = hierarchyImages(manifest.bestHierarchy, width, value);
    return { visible: age >= 0 && age < end, alpha: value("", "m_Alpha", 1), duration: end, images };
  }
  function sampleFeedbackShading(manifest, sample, width = 720) {
    const alpha = (sample.alpha ?? 1) * (sample.masterAlpha ?? 1), visible = !!sample.text && alpha > 0;
    return { visible, alpha, images: visible ? hierarchyImages(manifest.feedbackHierarchy, width, void 0, sample.scale ?? 1) : [] };
  }

  // TuneTown/Resources/RhythmReference/original-accuracy-text.mjs
  var identity5 = () => new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  function layoutAccuracyText(manifest, text, { fontSize = 42, scale: scale2 = 1, bold = false, center = "cap", color: color3 = [1, 1, 1, 1], x = 0, y = 0, fontId = "104594", characterSpacing = manifest.texts["106463"].m_characterSpacing, baselineOffset = 0 } = {}) {
    const font = manifest.fonts[fontId], face = font.m_FaceInfo, padding = font.m_AtlasPadding;
    const glyphScale = fontSize / face.m_PointSize * face.m_Scale * scale2;
    const spacing = characterSpacing * fontSize * 0.01 * scale2;
    const glyphMap = new Map(font.m_GlyphTable.map((g) => [g.m_Index, g])), charMap = new Map(font.m_CharacterTable.map((c) => [c.m_Unicode, c.m_GlyphIndex]));
    const glyphs = Array.from(String(text), (ch) => glyphMap.get(charMap.get(ch.codePointAt(0)))).filter(Boolean);
    const width = glyphs.reduce((sum, g) => sum + g.m_Metrics.m_HorizontalAdvance * glyphScale + spacing, 0) - (glyphs.length ? spacing : 0);
    const bounds = glyphs.reduce((b, g) => [Math.min(b[0], g.m_Metrics.m_HorizontalBearingY - g.m_Metrics.m_Height), Math.max(b[1], g.m_Metrics.m_HorizontalBearingY)], [Infinity, -Infinity]);
    const baseline = (center === "geometry" && glyphs.length ? -(bounds[0] + bounds[1]) * 0.5 * glyphScale : -face.m_CapLine * 0.5 * glyphScale) + baselineOffset;
    const positions = [], normals = [], uvs = [], colors = [], extras = [];
    let cursor = -width / 2;
    for (const glyph of glyphs) {
      const m = glyph.m_Metrics, r = glyph.m_GlyphRect;
      if (r.m_Width && r.m_Height) {
        const left = x + cursor + (m.m_HorizontalBearingX - padding) * glyphScale, right = left + (m.m_Width + padding * 2) * glyphScale;
        const top = y + baseline + (m.m_HorizontalBearingY + padding) * glyphScale, bottom = top - (m.m_Height + padding * 2) * glyphScale;
        for (const [px, py, u, v] of [[left, bottom, 0, 0], [right, bottom, 1, 0], [left, top, 0, 1], [left, top, 0, 1], [right, bottom, 1, 0], [right, top, 1, 1]]) {
          positions.push(px, py, 0);
          normals.push(0, 0, -1);
          colors.push(...color3);
          uvs.push((r.m_X - padding + u * (r.m_Width + padding * 2)) / font.m_AtlasWidth, (r.m_Y - padding + v * (r.m_Height + padding * 2)) / font.m_AtlasHeight, 0, bold ? -glyphScale : glyphScale);
          extras.push(0, 0);
        }
      }
      cursor += m.m_HorizontalAdvance * glyphScale + spacing;
    }
    return { positions, normals, uvs, colors, extras, width, glyphScale, baseline, glyphCount: glyphs.length };
  }
  var component3 = (node, type) => node.components.find((c) => c.type === type)?.data;
  var tintAlpha = (color3, alpha) => [...color3.slice(0, 3), (color3[3] ?? 1) * alpha];
  function transformTextGeometry(geometry2, matrix, scale2) {
    const p = geometry2.positions;
    for (let i = 0; i < p.length; i += 3) {
      const x = p[i], y = p[i + 1];
      p[i] = matrix[0] * x + matrix[2] * y + matrix[4];
      p[i + 1] = matrix[1] * x + matrix[3] * y + matrix[5];
    }
    for (let i = 3; i < geometry2.uvs.length; i += 4) geometry2.uvs[i] *= scale2;
    return geometry2;
  }
  function layoutFeedbackText(manifest, { text = "", bonus = text === "PERFECT+", streakText = "", color: color3 = [1, 1, 1, 1], alpha = 1, scale: scale2 = 1, streakAlpha = 1, streakScale = 1, streakColor = color3, masterAlpha = 1, y = 0, characterSpacing } = {}) {
    const root = manifest.feedbackHierarchy, rootRect = component3(root, "RectTransform"), mainNode = root.children.find((n) => component3(n, "TextMeshProUGUI")), mainDef = component3(mainNode, "TextMeshProUGUI");
    const owner = { width: 720, height: 125.60000610351562, pivot: [0.5, 0.5], transform: [1, 0, 0, 1, 0, y], scale: [1, 1] };
    const rootBox = hudRectTransform(rootRect, owner, { scale: { x: scale2, y: scale2, z: 1 } }), result = [];
    if (text && alpha * masterAlpha > 0) {
      const label = bonus ? text.replace(/\+$/, "") : text, size = mainDef.m_enableAutoSizing ? mainDef.m_fontSizeMax : mainDef.m_fontSize;
      const main = layoutAccuracyText(manifest, label, { fontSize: size, color: tintAlpha(color3, alpha * masterAlpha), characterSpacing: characterSpacing ?? mainDef.m_characterSpacing });
      const mainBox = { width: main.width, height: rootBox.height, pivot: [0.5, 0.5], transform: rootBox.transform, scale: rootBox.scale };
      result.push({ role: "feedback", text: label, ...transformTextGeometry(main, mainBox.transform, scale2) });
      const plusNode = mainNode.children.find((n) => component3(n, "TextMeshProUGUI"));
      if (bonus && plusNode?.active) {
        const def = component3(plusNode, "TextMeshProUGUI"), rect = component3(plusNode, "RectTransform"), font = manifest.fonts[String(def.m_fontAsset.m_PathID)], face = font.m_FaceInfo;
        const rich = def.m_text, sizeTag = rich.match(/<size=([\d.]+)>/), sup = rich.includes("<sup>"), fontSize = sizeTag ? Number(sizeTag[1]) : def.m_fontSize;
        const fontScale = sup ? face.m_SuperscriptSize : 1, baseSize = def.m_fontSize;
        const box = hudRectTransform(rect, mainBox), centerX = box.width * (0.5 - box.pivot[0]), centerY = box.height * (0.5 - box.pivot[1]);
        const baselineOffset = sup ? face.m_SuperscriptOffset * baseSize / face.m_PointSize * face.m_Scale * fontScale : 0;
        const plus2 = layoutAccuracyText(manifest, rich.replace(/<[^>]*>/g, ""), { fontId: String(def.m_fontAsset.m_PathID), fontSize, scale: fontScale, characterSpacing: def.m_characterSpacing, color: tintAlpha(color3, alpha * masterAlpha), x: centerX, y: centerY, baselineOffset });
        result.push({ role: "bonus", text: "+", richText: rich, rect: box, ...transformTextGeometry(plus2, box.transform, scale2) });
      }
    }
    if (streakText && streakAlpha * masterAlpha > 0) {
      const def = manifest.texts["105873"], ancestors = manifest.textAncestors.streak, info = ancestors.find((n) => n.name === "Streak Info").transform;
      const infoBox = hudRectTransform(info, owner, { scale: { x: streakScale, y: streakScale, z: 1 } }), box = hudRectTransform(component3(manifest.streakHierarchy, "RectTransform"), infoBox);
      const streak = layoutAccuracyText(manifest, streakText, { fontSize: def.m_fontSize, bold: !!(def.m_fontStyle & 1), center: "geometry", characterSpacing: def.m_characterSpacing, color: tintAlpha(streakColor, streakAlpha * masterAlpha) });
      result.push({ role: "streak", text: streakText, ...transformTextGeometry(streak, box.transform, streakScale) });
    }
    return result;
  }
  var OriginalAccuracyText = class {
    constructor(gl) {
      this.gl = gl;
    }
    async load(gl = this.gl) {
      this.gl = gl;
      if (!gl) throw new Error("OriginalAccuracyText requires a WebGL context.");
      this.manifest = await (await fetch("assets/visuals/hud-vfx/manifest.json")).json();
      const shader = this.manifest.fontShader, sources = await Promise.all([shader.vertex, shader.fragment].map((url) => fetch(url).then((r) => r.text())));
      this.program = gl.createProgram();
      for (let i = 0; i < 2; i++) {
        const s = gl.createShader(i ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
        gl.shaderSource(s, sources[i].replaceAll("gl_FragData[0]", "gl_FragColor"));
        gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
        gl.attachShader(this.program, s);
      }
      gl.linkProgram(this.program);
      if (!gl.getProgramParameter(this.program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.program));
      this.uniforms = /* @__PURE__ */ new Map();
      this.u = (name) => {
        if (!this.uniforms.has(name)) this.uniforms.set(name, gl.getUniformLocation(this.program, name));
        return this.uniforms.get(name);
      };
      this.attributes = Object.fromEntries(["in_POSITION0", "in_NORMAL0", "in_COLOR0", "in_TEXCOORD0", "in_TEXCOORD1"].map((n) => [n, gl.getAttribLocation(this.program, n)]));
      this.buffers = Array.from({ length: 5 }, () => gl.createBuffer());
      const image = new Image();
      image.src = assetURL(this.manifest.fontAtlas);
      await image.decode();
      this.atlas = gl.createTexture();
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.atlas);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      for (const [p, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, p, v);
      this.white = gl.createTexture();
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, this.white);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([255, 255, 255, 255]));
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      this.ready = true;
      return this;
    }
    draw({ width, height, yFraction = 0.7, ...sample }) {
      if (!this.ready) return;
      const gl = this.gl, m = this.manifest, referenceWidth = 720, referenceHeight = height / width * referenceWidth;
      gl.useProgram(this.program);
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      gl.enable(gl.BLEND);
      gl.colorMask(true, true, true, true);
      gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA);
      for (const [name, value] of Object.entries(m.fontMaterial.floats)) gl.uniform1f(this.u(name), value);
      for (const [name, value] of Object.entries(m.fontMaterial.colors)) gl.uniform4f(this.u(name), value.r, value.g, value.b, value.a);
      for (const name of ["hlslcc_mtx4x4unity_ObjectToWorld[0]", "hlslcc_mtx4x4unity_WorldToObject[0]", "hlslcc_mtx4x4_EnvMatrix[0]"]) gl.uniform4fv(this.u(name), identity5());
      const projection = new Float32Array([2 / referenceWidth, 0, 0, 0, 0, 2 / referenceHeight, 0, 0, 0, 0, -1, 0, 0, 0, 0, 1]);
      for (const name of ["hlslcc_mtx4x4unity_MatrixVP[0]", "hlslcc_mtx4x4glstate_matrix_projection[0]"]) gl.uniform4fv(this.u(name), projection);
      gl.uniform4f(this.u("_ScreenParams"), gl.canvas.width, gl.canvas.height, 1 + 1 / gl.canvas.width, 1 + 1 / gl.canvas.height);
      gl.uniform3f(this.u("_WorldSpaceCameraPos"), 0, 0, -10);
      gl.uniform4f(this.u("_FaceTex_ST"), 1, 1, 0, 0);
      gl.uniform4f(this.u("_OutlineTex_ST"), 1, 1, 0, 0);
      gl.uniform4f(this.u("_Time"), 0, 0, 0, 0);
      gl.uniform1i(this.u("_MainTex"), 0);
      gl.uniform1i(this.u("_FaceTex"), 1);
      gl.uniform1i(this.u("_OutlineTex"), 1);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.atlas);
      gl.activeTexture(gl.TEXTURE1);
      gl.bindTexture(gl.TEXTURE_2D, this.white);
      const y = referenceHeight * (yFraction - 0.5);
      for (const data of layoutFeedbackText(m, { ...sample, y })) {
        for (const [i, name, size, source] of [[0, "in_POSITION0", 3, data.positions], [1, "in_NORMAL0", 3, data.normals], [2, "in_COLOR0", 4, data.colors], [3, "in_TEXCOORD0", 4, data.uvs], [4, "in_TEXCOORD1", 2, data.extras]]) {
          const location = this.attributes[name];
          if (location < 0) continue;
          gl.bindBuffer(gl.ARRAY_BUFFER, this.buffers[i]);
          gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(source), gl.DYNAMIC_DRAW);
          gl.enableVertexAttribArray(location);
          gl.vertexAttribPointer(location, size, gl.FLOAT, false, 0, 0);
        }
        gl.drawArrays(gl.TRIANGLES, 0, data.positions.length / 3);
      }
      gl.depthMask(true);
      gl.enable(gl.DEPTH_TEST);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    }
  };

  // TuneTown/Resources/RhythmReference/native-track-vfx.mjs
  var identity6 = () => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  var xyz2 = (v) => [v.x, v.y, v.z];
  var norm3 = (v) => {
    const n = Math.hypot(...v) || 1;
    return v.map((x) => x / n);
  };
  function buildTrackVfxGroups(manifest) {
    const groups = [];
    for (const [key, c] of Object.entries(manifest.definitions)) {
      if (c.class !== "VisualIntensityVFX") continue;
      const d = c.data, definition = manifest.definitions["scene:" + d.vfxDefinition.m_PathID].data, colorDefinition = manifest.definitions["scene:" + d.colorDefinition.m_PathID].data;
      const controlled = d.particleSystems.map((p) => "scene:" + p.m_PathID), controlledSet = new Set(controlled);
      const systems = Object.keys(manifest.systems).filter((k) => controlledSet.has(k) || manifest.systems[k].transformChain.some((t) => controlledSet.has(t.particle)));
      groups.push({ key, systems, controlled, definition, colorDefinition, colorSource: d.defaultColorSource, alternateColorSource: d.alternateColorSource, minimum: definition.IntensityLevelForPlay });
    }
    return groups;
  }
  function trackVfxTransforms(manifest, track2, rules2) {
    const matrices = /* @__PURE__ */ new Map(), sourceToGo = (id) => "scene:" + manifest.positionTransforms[id].m_GameObject.m_PathID;
    matrices.rotations = /* @__PURE__ */ new Map();
    for (const d of manifest.settings.positioners) {
      const point = track2.sample(d.positionValue), a = track2.sample(d.rotationStartValue), b = track2.sample(d.rotationEndValue), f5 = norm3([a.x - b.x, a.y - b.y, a.z - b.z]);
      const r = norm3([f5[2], 0, -f5[0]]), u = [f5[1] * r[2] - f5[2] * r[1], f5[2] * r[0] - f5[0] * r[2], f5[0] * r[1] - f5[1] * r[0]];
      const c = track2.sample(d.scalingStartValue), e = track2.sample(d.scalingEndValue), distance = Math.hypot(c.x - e.x, c.y - e.y, c.z - e.z), scaler = manifest.positionScalers[d.scaling.m_PathID], system = manifest.systems["scene:" + scaler.particle.m_PathID];
      const shape = xyz2(system.data.ShapeModule.m_Scale), multiplier = xyz2(scaler.shapeMultiplier), ratio = distance / shape.reduce((n, v, i) => n + v * multiplier[i], 0), scale2 = xyz2(scaler.outputScaleMultiplier).map((v) => v * ratio);
      const p = [(d.laneIndex - 1) * (track2.fullWidth / 3) * d.laneWidthMultiplier, point.y, point.z];
      matrices.set(sourceToGo(d.toPosition.m_PathID), [r[0] * scale2[0], r[1] * scale2[0], r[2] * scale2[0], 0, u[0] * scale2[1], u[1] * scale2[1], u[2] * scale2[1], 0, f5[0] * scale2[2], f5[1] * scale2[2], f5[2] * scale2[2], 0, ...p, 1]);
      matrices.rotations.set(sourceToGo(d.toPosition.m_PathID), [...r, 0, ...u, 0, ...f5, 0, 0, 0, 0, 1]);
    }
    const camera = manifest.gameCamera.camera, half = camera["orthographic size"], center = (rules2.hudCircleCenterYFraction - 0.5) * half * 2;
    for (const ptr of manifest.settings.moveToCircleCenter) {
      const source = sourceToGo(ptr.m_PathID), m = identity6();
      m[13] = center;
      matrices.set(source, m);
      matrices.rotations.set(source, identity6());
    }
    return matrices;
  }
  function trackVfxSystemMatrix(system, transforms) {
    let matrix = identity6();
    for (const t of system.transformChain) {
      matrix = transforms.get(t.key) || multiply(matrix, compose(t.position, t.rotation, t.scale));
    }
    return matrix;
  }
  function trackVfxSystemRotation(system, transforms) {
    let matrix = identity6();
    for (const t of system.transformChain) matrix = transforms.rotations.get(t.key) || multiply(matrix, compose([0, 0, 0], t.rotation, [1, 1, 1]));
    return matrix;
  }
  function trackVfxOrthographicTrack(manifest, track2) {
    const camera = manifest.gameCamera.camera, half = camera["orthographic size"], aspect = track2.width / track2.height, n = camera["near clip plane"], f5 = camera["far clip plane"];
    const vp = new Float32Array([1 / (half * aspect), 0, 0, 0, 0, 1 / half, 0, 0, 0, 0, 2 / (f5 - n), 0, 0, 0, (20 - f5 - n) / (f5 - n), 1]);
    return { vp, view: track2.view, fadeUniform: () => [1e8, 1e8, 1e8, 1e8] };
  }
  var OriginalTrackVFX = class {
    constructor(gl) {
      this.gl = gl;
      this.renderer = new OriginalParticles(gl);
      this.instances = /* @__PURE__ */ new Map();
    }
    async load() {
      await this.renderer.load("assets/visuals/track-vfx/manifest.json");
      this.manifest = this.renderer.manifest;
      this.groups = buildTrackVfxGroups(this.manifest);
      return this;
    }
    reset(time = 0) {
      this.instances.clear();
      this.lastTime = time;
      this.sampleTime = void 0;
      this.sampleBatches = [];
      this.seed = Math.random() * 4294967296 >>> 0;
    }
    draw(time, track2, chart, speed, rules2, engine, { pass = "track", features: features2 = engine.deviceFeatures } = {}) {
      if (!this.manifest) return;
      if (this.chart !== chart || time < this.lastTime - 1e-5) {
        this.chart = chart;
        this.reset(time);
      }
      this.lastTime = time;
      if (features2?.gameTrackVfx === false) {
        this.instances.clear();
        return;
      }
      if (this.sampleTime === time && this.sampleTrack === track2) {
        this.renderBatches(this.sampleBatches, track2, pass);
        return;
      }
      const intensity = rules2.background.streakVisuals[chart.difficultyId]?.[engine.tierIndex]?.intensity ?? 0, palette = streakPaletteAt(time, chart, rules2, engine.streakEvents), transforms = trackVfxTransforms(this.manifest, track2, rules2), batches = /* @__PURE__ */ new Map();
      for (const group of this.groups) {
        let state2 = this.instances.get(group.key);
        if (!state2) {
          state2 = { color: new ParticleColorState(group.colorDefinition), emitters: group.systems.map((key, i) => ({ key, emitter: new ParticleEmitter(this.manifest.systems[key], this.seed ^ i * 7919 + group.minimum * 1013) })) };
          for (const e of state2.emitters) e.emitter.reset(time);
          this.instances.set(group.key, state2);
        }
        const color3 = state2.color.update(time, intensity, sourceParticleColor(group.colorSource, chart, this.manifest.songColors, palette), sourceParticleColor(group.alternateColorSource, chart, this.manifest.songColors, palette)), addition = additionalParticleSize(group.definition, intensity);
        for (const { key, emitter } of state2.emitters) {
          const system = this.manifest.systems[key], matrix = trackVfxSystemMatrix(system, transforms), rotationMatrix = trackVfxSystemRotation(system, transforms), controlled = group.controlled.includes(key), base = system.data.InitialModule.startSize.scalar || 1;
          emitter.advance(time, matrix, { emitting: intensity >= group.minimum, startColor: controlled ? color3 : null, localScale: system.transformChain.at(-1).scale, rotationMatrix, sizeMultiplier: controlled ? (base + addition) / base : 1 });
          for (const particle of emitter.particles(time, matrix)) {
            const id = system.layer + ":" + particle.material;
            if (!batches.has(id)) batches.set(id, { material: this.manifest.materials[particle.material], particles: [], layer: system.layer });
            batches.get(id).particles.push({ particle, matrix: rotationMatrix });
          }
        }
      }
      this.sampleTime = time;
      this.sampleTrack = track2;
      this.sampleBatches = [...batches.values()];
      this.renderBatches(this.sampleBatches, track2, pass);
    }
    renderBatches(batches, track2, pass) {
      const viewportHeight = 768 * track2.height / track2.width, ortho = trackVfxOrthographicTrack(this.manifest, track2);
      for (const batch of batches) {
        if (pass === "background" !== (batch.layer !== 16)) continue;
        this.renderer.renderBatch({ ...batch, projection: batch.layer === 16 ? track2.vp : ortho.vp, view: track2.view, cameraPos: [0, 0, -10] }, track2, viewportHeight);
      }
      this.gl.colorMask(true, true, true, true);
      this.gl.depthMask(true);
      this.gl.enable(this.gl.DEPTH_TEST);
      this.gl.blendFunc(this.gl.SRC_ALPHA, this.gl.ONE_MINUS_SRC_ALPHA);
    }
  };

  // TuneTown/Resources/RhythmReference/native-track-equalizer.mjs
  var rgba5 = (v) => Array.isArray(v) ? v : [...(v || "#FFFFFF").replace("#", "").match(/../g).map((x) => parseInt(x, 16) / 255), 1].slice(0, 4);
  var color2 = (v) => Array.isArray(v) ? v : ["r", "g", "b", "a"].map((k) => v[k]);
  var mix4 = (a, b, p) => a.map((v, i) => v + (b[i] - v) * p);
  var add2 = (a, b) => a.map((v, i) => v + b[i]);
  var scale = (v, s) => v.map((x) => x * s);
  var cross4 = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  var rotate = (v, axis, degrees) => {
    const r = degrees * Math.PI / 180, c = Math.cos(r), s = Math.sin(r), d = axis.reduce((a, x, i) => a + x * v[i], 0);
    return v.map((x, i) => x * c + cross4(axis, v)[i] * s + axis[i] * d * (1 - c));
  };
  function trackEQSampleIndex(index, count = 32) {
    const group = Math.trunc(index / count), value = index % count;
    return group % 2 ? count - 1 - value : value;
  }
  function trackEQIntensity(time, chart, rules2, events, definition, duration = 0.5) {
    let fraction = 0, fractionFrom = 0, fractionTo = 0, fractionStart = -Infinity;
    let percent = definition.DefaultColorIntensity, percentFrom = percent, percentTo = percent, percentStart = -Infinity, intensity = 0;
    const at = (t, from, to, start) => from + (to - from) * clamp3((t - start) / duration);
    for (const event of events || []) {
      if (event.time > time) break;
      const next = rules2.background.streakVisuals[chart.difficultyId]?.[event.index]?.intensity ?? 0;
      if (next === intensity) continue;
      fraction = at(event.time, fractionFrom, fractionTo, fractionStart);
      let target = fraction;
      for (const row of definition.equalizerLengthsForVisualIntensity) if (row.VisualIntensity <= next) target = row.TrackEqualizerLength;
      if (target !== fraction) {
        fractionFrom = fraction;
        fractionTo = target;
        fractionStart = event.time;
      }
      const p = next >= definition.IntensityLevelForChange ? definition.ColorIntensityAtLevelForChange : definition.DefaultColorIntensity;
      if (p !== percentTo) {
        percentFrom = at(event.time, percentFrom, percentTo, percentStart);
        percentTo = p;
        percentStart = event.time;
      }
      intensity = next;
    }
    return { fraction: at(time, fractionFrom, fractionTo, fractionStart), colorPercent: at(time, percentFrom, percentTo, percentStart), intensity };
  }
  function trackEQLocalFade(track2, fraction, constants) {
    const end = 1 - fraction, start = Math.max(end + constants.fadeSpanProgress, 0), a = track2.sample(start), b = track2.sample(end);
    return [a.y, a.z, Math.max(b.y - a.y, constants.fadeMinimum), Math.max(b.z - a.z, constants.fadeMinimum)];
  }
  function buildTrackEQMesh(track2, manifest, samples, trackStartColor, trackEndColor) {
    const settings = manifest.settings, c = manifest.constants, sp = manifest.sprite, vertices = [], uv = [], colors = [], indices = [], bars = [];
    const referenceA = track2.sample(1), referenceB = track2.sample(c.capReferenceProgress), baseWidth = Math.hypot(referenceB.x - referenceA.x, referenceB.y - referenceA.y, referenceB.z - referenceA.z);
    const naturalHeight = baseWidth * sp.rect[1] / sp.rect[0], bottomCap = naturalHeight * sp.border[1] / sp.rect[1], topCap = naturalHeight * sp.border[3] / sp.rect[1], zeroHeight = bottomCap + topCap;
    const half = track2.fullWidth * 0.5, gap = track2.laneWidth * settings.edgeGapInLaneWidths;
    const innerHeight = Math.max(zeroHeight, track2.laneWidth * settings.maxInnerBarHeightInLaneWidths), outerHeight = Math.max(zeroHeight, track2.laneWidth * settings.maxOuterBarHeightInLaneWidths);
    const outer = sp.outerUV, inner = sp.innerUV, sourceUV = [[outer[0], outer[3]], [outer[0], inner[3]], [outer[0], inner[1]], [outer[0], outer[1]], [outer[2], outer[1]], [outer[2], inner[1]], [outer[2], inner[3]], [outer[2], outer[3]]];
    const triangle = [0, 1, 7, 1, 6, 7, 1, 2, 6, 2, 5, 6, 2, 3, 5, 3, 4, 5];
    function point(progress2) {
      const p = track2.sample(progress2), axis = [0, p.dy, p.dz];
      return { p: [p.x, p.y, p.z], side: [1, 0, 0], axis };
    }
    function endpoints(p, family) {
      const right = family < 2, innerFamily = family % 2 === 0, side = p.side;
      if (innerFamily) return { begin: add2(p.p, scale(side, right ? half - gap : -half + gap)), direction: scale(side, right ? -1 : 1), height: innerHeight };
      const d = rotate(side, p.axis, right ? -settings.offTrackAngle : settings.offTrackAngle), direction = scale(d, right ? 1 : -1);
      return { begin: add2(add2(p.p, scale(side, right ? half : -half)), scale(direction, gap)), direction, height: outerHeight };
    }
    for (let station = 0; station < c.barsPerTrack; station++) {
      const start = station * c.barProgressStep + 1, end = start + c.barProgressStep, padding = (start - end) * c.barGapFraction * 0.5, aProgress = start - padding, bProgress = end + padding;
      const a = point(aProgress), b = point(bProgress), sampleIndex = trackEQSampleIndex(station, settings.numRealSamples), sample = samples?.[sampleIndex] ?? 0;
      const ca = mix4(trackStartColor, trackEndColor, 1 - aProgress), cb = mix4(trackStartColor, trackEndColor, 1 - bProgress);
      for (let family = 0; family < 4; family++) {
        const ea = endpoints(a, family), eb = endpoints(b, family), extent = bottomCap + (ea.height - zeroHeight) * sample, o = vertices.length;
        const va = [0, bottomCap, extent, extent + topCap].map((d) => add2(ea.begin, scale(ea.direction, d)));
        const vb = [extent + topCap, extent, bottomCap, 0].map((d) => add2(eb.begin, scale(eb.direction, d)));
        vertices.push(...va, ...vb);
        uv.push(...sourceUV.map((v) => [...v]));
        for (let j = 0; j < triangle.length; j += 3) {
          const t = triangle.slice(j, j + 3);
          if (family === 1 || family === 2) [t[1], t[2]] = [t[2], t[1]];
          indices.push(...t.map((i) => o + i));
        }
        const innerColor = color2(settings.innerColor);
        colors.push(...Array.from({ length: 4 }, () => family % 2 === 0 ? [...innerColor] : [...ca]), ...Array.from({ length: 4 }, () => family % 2 === 0 ? [...innerColor] : [...cb]));
      }
      bars.push({ station, sampleIndex, startProgress: aProgress, endProgress: bProgress });
    }
    return { vertices, uv, colors, indices, bars, baseWidth, bottomCap, topCap, innerHeight, outerHeight };
  }
  var NativeTrackEqualizer = class {
    constructor(gl, manifest) {
      this.gl = gl;
      this.buffers = [];
      if (manifest) this.manifest = manifest;
    }
    async load() {
      this.manifest ??= await (await fetch("assets/visuals/track-equalizer/manifest.json")).json();
      this.eqScene = await (await fetch("assets/visuals/visualizer/scene.json")).json();
      if (this.gl) {
        const m = this.manifest.materials[this.manifest.material], s = m.shaderSource;
        this.program = await loadProgram(this.gl, s.vertex, s.fragment);
        this.u = uniformLocations(this.gl, this.program);
        this.textures = await loadTextures(this.gl, this.manifest.textures);
      }
      this.ready = true;
      return this;
    }
    mesh(time, track2, chart, rules2, engine = {}, options = {}) {
      const m = this.manifest;
      if (!m) return null;
      const features2 = options.features || engine.deviceFeatures || {};
      if (features2.gameTrackEqualizers === false || options.visualsEnabled === false) return null;
      const state2 = trackEQIntensity(time, chart, rules2, engine.streakEvents, m.definition, m.constants.fractionTweenSeconds), fraction = options.fraction ?? state2.fraction;
      const song = this.eqScene?.songColors?.[chart.source?.songId ?? chart.id] || {}, defaultColor = color2(m.settings.offTrackColor), base = rgba5(options.baseColor || song.base || chart.color), dark = rgba5(options.darkColor || song.dark || "#000000");
      const start = mix4(defaultColor, dark, state2.colorPercent), end = mix4(defaultColor, base, state2.colorPercent);
      const eq = options.samples ?? (this.eqScene ? visualizerEQ(this.eqScene, engine.visualizerEQ).samples32 : Array(m.settings.numRealSamples).fill(0));
      if (this.lastChart !== chart) {
        this.lastChart = chart;
        this.lastSamples = Array(m.settings.numRealSamples).fill(1);
      }
      if (options.processingEnabled !== false) this.lastSamples = [...eq];
      const mesh = buildTrackEQMesh(track2, m, this.lastSamples, start, end);
      return { ...mesh, state: state2, fraction, material: m.materials[m.material], uniforms: { _LocalFadeData: trackEQLocalFade(track2, fraction, m.constants), _TrackBendData: options.bendData || [1e8, 1e8, 1e8, 1e8], _TrackBendDirection: options.bendDirection || [0, 0] }, vp: track2.vp };
    }
    draw(time, track2, chart, rules2, engine, options = {}) {
      if (!this.ready || !this.gl) return;
      const mesh = this.mesh(time, track2, chart, rules2, engine, options);
      if (!mesh) return;
      const gl = this.gl, u = this.u;
      gl.useProgram(this.program);
      gl.uniform4fv(u("hlslcc_mtx4x4unity_ObjectToWorld[0]"), identityMatrix());
      gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixVP[0]"), mesh.vp);
      for (const [name, value] of Object.entries(mesh.uniforms)) gl[value.length === 2 ? "uniform2fv" : "uniform4fv"](u(name), value);
      const binding = mesh.material.textures._MainTex;
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.textures.get(binding.texture));
      gl.uniform1i(u("_MainTex"), 0);
      gl.uniform4fv(u("_MainTex_ST"), [...binding.scale, ...binding.offset]);
      const expand = (data) => mesh.indices.flatMap((i) => data[i]);
      uploadAttributes(gl, this.program, this.buffers, [["in_POSITION0", 3, expand(mesh.vertices)], ["in_TEXCOORD0", 2, expand(mesh.uv)], ["in_COLOR0", 4, expand(mesh.colors)]]);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.depthMask(false);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      gl.enable(gl.CULL_FACE);
      gl.frontFace(gl.CW);
      gl.cullFace(gl.BACK);
      gl.colorMask(true, true, true, true);
      gl.drawArrays(gl.TRIANGLES, 0, mesh.indices.length);
      gl.disable(gl.CULL_FACE);
      gl.depthMask(true);
    }
  };

  // TuneTown/Resources/RhythmReference/original-hud-renderer.mjs
  function hudSpriteGeometry(image, { width, height, yFraction = 0.7, reference = true } = {}) {
    const referenceHeight = height / width * 720;
    const positions = [], uvs = [], colors = [], pivot = image.pivot || [0.5, 0.5];
    const scale2 = image.scale || [1, 1], angle = image.rotation || 0, c = Math.cos(angle), s = Math.sin(angle);
    for (const [u, v] of [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]) {
      let x = (u - pivot[0]) * image.width, y = (v - pivot[1]) * image.height;
      if (image.transform) {
        const [a, b, c2, d, tx, ty] = image.transform;
        [x, y] = [a * x + c2 * y + tx, b * x + d * y + ty];
      } else {
        [x, y] = [x * scale2[0], y * scale2[1]];
        [x, y] = [image.x + c * x - s * y, image.y + (reference ? 1 : -1) * (s * x + c * y)];
      }
      if (reference) {
        x -= 360;
        y += referenceHeight * (yFraction - 0.5) - 50;
      } else {
        x = (x - width / 2) * 720 / width;
        y = (height / 2 - y) * 720 / width;
      }
      positions.push(x, y, 0);
      uvs.push(u, v);
      colors.push(...image.color || [1, 1, 1, 1]);
    }
    return { positions, uvs, colors };
  }
  var OriginalHUDRenderer = class {
    constructor(gl) {
      this.gl = gl;
      this.buffers = [];
      this.programs = /* @__PURE__ */ new Map();
    }
    async load(manifest, checkpoint) {
      this.manifest = manifest;
      const gl = this.gl;
      const textures = {};
      for (const sprite of [...Object.values(manifest.sprites), ...checkpoint?.sprites || []]) textures[sprite.url] = sprite;
      this.textures = await loadTextures(gl, textures);
      for (const [role, source] of Object.entries(manifest.spriteShaders)) {
        const shader = source.variants.find((s) => !s.clipRect && s.alphaClip === source.alphaClip) || source.variants.find((s) => !s.clipRect);
        const program = await loadProgram(gl, shader.vertex, shader.fragment);
        this.programs.set(role, { program, u: uniformLocations(gl, program), source });
      }
    }
    drawImages(images, { width, height, yFraction, alpha = 1, tint = [1, 1, 1, 1], reference = true } = {}) {
      if (alpha <= 0) return;
      const gl = this.gl, rh = height / width * 720;
      const projection = new Float32Array([2 / 720, 0, 0, 0, 0, 2 / rh, 0, 0, 0, 0, -1, 0, 0, 0, 0, 1]);
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      gl.enable(gl.BLEND);
      for (const image of images) {
        const role = image.blend === "lighter" ? "additive" : "normal", { program, u, source } = this.programs.get(role);
        const url = image.url || this.manifest.sprites[image.sprite]?.url, texture = this.textures.get(url);
        if (!texture) continue;
        const geometry2 = hudSpriteGeometry(image, { width, height, yFraction, reference });
        gl.useProgram(program);
        gl.uniform4fv(u("hlslcc_mtx4x4unity_ObjectToWorld[0]"), identityMatrix());
        gl.uniform4fv(u("hlslcc_mtx4x4unity_MatrixVP[0]"), projection);
        gl.uniform4fv(u("_Color"), [tint[0], tint[1], tint[2], (tint[3] ?? 1) * alpha]);
        gl.uniform4f(u("_TextureSampleAdd"), 0, 0, 0, 0);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, texture);
        gl.uniform1i(u("_MainTex"), 0);
        uploadAttributes(gl, program, this.buffers, [["in_POSITION0", 3, geometry2.positions], ["in_COLOR0", 4, geometry2.colors], ["in_TEXCOORD0", 2, geometry2.uvs]]);
        const factors = [gl.ZERO, gl.ONE, gl.DST_COLOR, gl.SRC_COLOR, gl.ONE_MINUS_DST_COLOR, gl.SRC_ALPHA, gl.ONE_MINUS_SRC_COLOR, gl.DST_ALPHA, gl.ONE_MINUS_DST_ALPHA, gl.SRC_ALPHA_SATURATE, gl.ONE_MINUS_SRC_ALPHA], b = source.blend;
        gl.blendFuncSeparate(factors[b.srcBlend], factors[b.destBlend], factors[b.srcBlendAlpha], factors[b.destBlendAlpha]);
        const mask = source.colorMask;
        gl.colorMask(!!(mask & 8), !!(mask & 4), !!(mask & 2), !!(mask & 1));
        gl.drawArrays(gl.TRIANGLES, 0, 6);
      }
      gl.colorMask(true, true, true, true);
      gl.depthMask(true);
      gl.enable(gl.DEPTH_TEST);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
    }
    drawShading(sample, viewport) {
      const frame = sampleFeedbackShading(this.manifest, sample);
      if (frame.visible) this.drawImages(frame.images, { ...viewport, alpha: frame.alpha });
    }
    drawPulse(sample, viewport) {
      const frame = sampleBestAnimation(this.manifest, sample.bestAge);
      if (frame.visible) this.drawImages(frame.images, { ...viewport, alpha: frame.alpha * (sample.masterAlpha ?? 1), tint: sample.graphicsColor ?? sample.color });
    }
    drawCheckpoint(images, viewport) {
      this.drawImages(images, { ...viewport, reference: false });
    }
  };

  // TuneTown/Resources/RhythmReference/native-switch-arrow.mjs
  var SOURCE_SWITCH_ARROW = Object.freeze({
    widthScale: 0.6000000238418579,
    bounds: { center: [29802322387695312e-24, 9313225746154785e-25, -19371509552001953e-23], extent: [0.30854177474975586, 0.019996019080281258, 0.29768091440200806] },
    bodyBounds: { extent: [0.3252790570259094, 0.09460326284170151, 0.5000151991844177] },
    tileWidthFraction: 0.8999999761581421,
    // InteractionUtils.CalculateFlickAngle direction table.
    angleDegrees: [0, 0, 180, 270, 90, 315, 45, 135, 225]
  });
  var SOURCE_SWITCH_ARROW_HAZE = Object.freeze({
    widthScale: 0.8999999761581421,
    bounds: { center: [0, -220252105442853e-23, 0], extent: [0.4856412410736084, 14887277757225093e-21, 0.48764586448669434] },
    heightScale: 1.100000023841858,
    childLocalY: -0.0980837345123291
  });
  var clamp10 = (x) => Math.max(0, Math.min(1, x));
  var cache2 = /* @__PURE__ */ new WeakMap();
  function switchArrowHeightOffset(laneWidth, bodyBounds = SOURCE_SWITCH_ARROW.bodyBounds) {
    return bodyBounds.extent[1] * (laneWidth * SOURCE_SWITCH_ARROW.tileWidthFraction / (bodyBounds.extent[2] * 2)) * 0.75;
  }
  function geometry(raw, laneWidth, settings) {
    const bounds = settings.sourceBounds ?? SOURCE_SWITCH_ARROW.bounds, widthScale = settings.widthScale ?? SOURCE_SWITCH_ARROW.widthScale;
    const upOffset = settings.upOffset ?? switchArrowHeightOffset(laneWidth, settings.bodyBounds);
    const key = JSON.stringify([laneWidth, bounds, widthScale, upOffset]);
    let variants = cache2.get(raw);
    if (!variants) {
      variants = /* @__PURE__ */ new Map();
      cache2.set(raw, variants);
    }
    if (variants.has(key)) return variants.get(key);
    const size = bounds.extent.map((v) => v * 2), width = laneWidth * widthScale, scale2 = width / size[2], height = size[0] * scale2;
    const vertices = new Float32Array(raw.vertices.length * 3);
    raw.vertices.forEach((v, index) => {
      const p = v.map((x, i) => size[i] ? clamp10((x - (bounds.center[i] - bounds.extent[i])) / size[i]) : 0);
      vertices.set([width * (0.5 - p[2]), size[1] * scale2 * p[1] + upOffset, height * (p[0] - 0.5)], index * 3);
    });
    const result = { vertices, normals: new Float32Array(raw.normals.flat()), uv: new Float32Array(raw.uv.flat()), indices: new Uint16Array(raw.indices), width, height, upOffset };
    variants.set(key, result);
    return result;
  }
  function buildSwitchArrowGeometry(raw, track2, path, note, time, arrowFeedback = {}, settings = {}) {
    const normalizedSpeed = settings.normalizedSpeed ?? nativeTrackSpeeds(track2, settings.modifier ?? 1, settings.speed ?? track2.config.timeToPerfect).normalizedSpeed;
    const root = nativeSwitchTransform(track2, { startTime: note.time, endTime: note.end, lane: note.lane, normalizedSpeed }, time);
    const tail = sampleSwitchPath(path, note.end), offset = arrowFeedback.offset ?? [0, 0];
    const localPosition = [tail.pos[0] + offset[0], settings.localPositionY ?? 0, nativeSwitchTimeToDistance(note.end - note.time, path.worldSpeed) + offset[1]];
    const degrees = settings.angleDegrees ?? SOURCE_SWITCH_ARROW.angleDegrees[note.direction] ?? 0, angle = degrees * Math.PI / 180;
    const child = compose(localPosition, [0, Math.sin(angle / 2), 0, Math.cos(angle / 2)], [1, 1, 1]);
    const objectToWorld = new Float32Array(multiply(root.objectToWorld, child));
    const m = objectToWorld, p = [m[12], m[13], m[14]];
    const worldToObject = new Float32Array([
      m[0],
      m[4],
      m[8],
      0,
      m[1],
      m[5],
      m[9],
      0,
      m[2],
      m[6],
      m[10],
      0,
      -(m[0] * p[0] + m[1] * p[1] + m[2] * p[2]),
      -(m[4] * p[0] + m[5] * p[1] + m[6] * p[2]),
      -(m[8] * p[0] + m[9] * p[1] + m[10] * p[2]),
      1
    ]);
    return { ...geometry(raw, track2.laneWidth, settings), objectToWorld, worldToObject, localPosition, rootProgress: root.progress, alpha: arrowFeedback.alpha ?? 1 };
  }
  function buildSwitchArrowHazeGeometry(raw, track2, path, note, time, settings = {}) {
    return buildSwitchArrowGeometry(raw, track2, path, note, time, { offset: [0, 0], alpha: 1 }, {
      sourceBounds: SOURCE_SWITCH_ARROW_HAZE.bounds,
      widthScale: SOURCE_SWITCH_ARROW_HAZE.widthScale,
      upOffset: switchArrowHeightOffset(track2.laneWidth, settings.bodyBounds) * SOURCE_SWITCH_ARROW_HAZE.heightScale,
      localPositionY: SOURCE_SWITCH_ARROW_HAZE.childLocalY * 2,
      ...settings
    });
  }

  // TuneTown/Resources/RhythmReference/original-renderer.mjs
  var identity7 = () => new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
  var OriginalNoteRenderer = class {
    constructor(canvas2) {
      this.canvas = canvas2;
      this.gl = canvas2.getContext("webgl", { alpha: false, antialias: true });
      if (!this.gl) throw new Error("WebGL is required for the original note graphics.");
      this.meshes = /* @__PURE__ */ new Map();
      this.textures = /* @__PURE__ */ new Map();
    }
    async load() {
      this.manifest = await (await fetch("assets/visuals/manifest.json")).json();
      this.visuals = await (await fetch("assets/visuals/visual-settings.json")).json();
      const shader = this.manifest.shader;
      const [vs, fs] = await Promise.all([fetch(shader.vertex).then((r) => r.text()), fetch(shader.fragment).then((r) => r.text())]);
      const gl = this.gl;
      const compile = (kind, text) => {
        const s = gl.createShader(kind);
        gl.shaderSource(s, text);
        gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
        return s;
      };
      this.program = gl.createProgram();
      gl.attachShader(this.program, compile(gl.VERTEX_SHADER, vs));
      gl.attachShader(this.program, compile(gl.FRAGMENT_SHADER, fs.replace("gl_FragData[0]", "gl_FragColor")));
      gl.linkProgram(this.program);
      if (!gl.getProgramParameter(this.program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.program));
      const [tv, tf] = await Promise.all([fetch(this.manifest.trackShader.vertex).then((r) => r.text()), fetch(this.manifest.trackShader.fragment).then((r) => r.text())]);
      this.trackProgram = gl.createProgram();
      gl.attachShader(this.trackProgram, compile(gl.VERTEX_SHADER, tv));
      gl.attachShader(this.trackProgram, compile(gl.FRAGMENT_SHADER, tf.replace("gl_FragData[0]", "gl_FragColor")));
      gl.linkProgram(this.trackProgram);
      if (!gl.getProgramParameter(this.trackProgram, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.trackProgram));
      this.trackU = Object.fromEntries(["hlslcc_mtx4x4unity_ObjectToWorld[0]", "hlslcc_mtx4x4unity_MatrixVP[0]", "_TrackBendData", "_TrackFadeData", "_TrackBendDirection", "_MainTex_ST", "_MainTex"].map((n) => [n, gl.getUniformLocation(this.trackProgram, n)]));
      this.trackA = Object.fromEntries(["in_POSITION0", "in_COLOR0", "in_TEXCOORD0"].map((n) => [n, gl.getAttribLocation(this.trackProgram, n)]));
      this.trackBuffers = [gl.createBuffer(), gl.createBuffer(), gl.createBuffer()];
      gl.useProgram(this.program);
      this.u = {};
      for (const name of ["hlslcc_mtx4x4unity_ObjectToWorld", "hlslcc_mtx4x4unity_WorldToObject", "hlslcc_mtx4x4unity_MatrixV", "hlslcc_mtx4x4unity_MatrixVP"]) this.u[name] = gl.getUniformLocation(this.program, name + "[0]");
      for (const name of ["_TrackBendData", "_TrackFadeData", "_TrackBendDirection", "_Albedo_ST", "_Blend", "_SolidColorOverride", "_SolidColor", "_Albedo", "_MatCap"]) this.u[name] = gl.getUniformLocation(this.program, name);
      this.a = Object.fromEntries(["in_POSITION0", "in_NORMAL0", "in_TEXCOORD0"].map((name) => [name, gl.getAttribLocation(this.program, name)]));
      for (const [name, raw] of Object.entries(this.manifest.meshes)) {
        const mesh = { count: raw.indices.length };
        mesh.raw = raw;
        mesh.minX = Math.min(...raw.vertices.map((v) => v[0]));
        mesh.rangeX = Math.max(...raw.vertices.map((v) => v[0])) - mesh.minX;
        mesh.positions = new Float32Array(raw.vertices.length * 3);
        mesh.normals = new Float32Array(raw.normals.length * 3);
        for (const [property, source] of [["position", raw.vertices], ["normal", raw.normals], ["uv", raw.uv]]) {
          mesh[property] = gl.createBuffer();
          gl.bindBuffer(gl.ARRAY_BUFFER, mesh[property]);
          gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(source.flat()), gl.STATIC_DRAW);
        }
        mesh.index = gl.createBuffer();
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.index);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(raw.indices), gl.STATIC_DRAW);
        this.meshes.set(name, mesh);
      }
      await Promise.all([this.loadTexture(this.manifest.textures.TapNote_Texture.url, 0), this.loadTexture(this.manifest.textures.MatCap_Flamingo.url, 1), this.loadTexture("assets/game/lanes_3.png", 2), this.loadTexture(this.visuals.targetSprites.PerfectBarSpriteMesh.url, 3), this.loadTexture(this.visuals.targetSprites.PerfectIndentSpriteMesh.url, 5), this.loadTexture(this.visuals.targetSprites.PerfectTextSpriteMesh.url, 6)]);
      const white = this.whiteTexture = gl.createTexture();
      gl.activeTexture(gl.TEXTURE4);
      gl.bindTexture(gl.TEXTURE_2D, white);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([255, 255, 255, 255]));
      gl.uniform1i(this.u._Albedo, 0);
      gl.uniform1i(this.u._MatCap, 1);
      gl.uniform4f(this.u._TrackFadeData, 1e8, 1e8, 1e8, 1e8);
      gl.uniform4f(this.u._TrackBendData, 1e8, 1e8, 1e8, 1e8);
      gl.uniform2f(this.u._TrackBendDirection, 0, 0);
      gl.uniform4f(this.u._Albedo_ST, 1, 1, 0, 0);
      gl.uniform1f(this.u._Blend, 1);
      gl.uniform1f(this.u._SolidColorOverride, 0);
      gl.uniform4f(this.u._SolidColor, 1, 1, 1, 1);
      gl.enable(gl.DEPTH_TEST);
      gl.depthFunc(gl.LEQUAL);
      gl.disable(gl.CULL_FACE);
      gl.enable(gl.BLEND);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      this.targetText = new OriginalTargetText(gl);
      await this.targetText.load();
      this.switches = new OriginalSwitchRenderer(gl);
      await this.switches.load();
      this.particles = new OriginalParticles(gl);
      await this.particles.load();
      this.trackVFX = new OriginalTrackVFX(gl);
      await this.trackVFX.load();
      this.trackEqualizer = new NativeTrackEqualizer(gl);
      await this.trackEqualizer.load();
      await this.loadNoteVFX();
      this.backgroundEffects = new OriginalEffectsRenderer(gl);
      await this.backgroundEffects.load();
      this.accuracyText = new OriginalAccuracyText(gl);
      await this.accuracyText.load();
      this.hudSprites = new OriginalHUDRenderer(gl);
      await this.hudSprites.load(this.accuracyText.manifest, this.particles.manifest.checkpoint);
      this.backgroundProgram = gl.createProgram();
      gl.attachShader(this.backgroundProgram, compile(gl.VERTEX_SHADER, "attribute vec2 position;varying vec2 uv;void main(){uv=(position+1.0)*.5;gl_Position=vec4(position,0.,1.);}"));
      gl.attachShader(this.backgroundProgram, compile(gl.FRAGMENT_SHADER, "precision mediump float;uniform sampler2D image;varying vec2 uv;void main(){gl_FragColor=texture2D(image,uv);}"));
      gl.linkProgram(this.backgroundProgram);
      if (!gl.getProgramParameter(this.backgroundProgram, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.backgroundProgram));
      this.backgroundTexture = gl.createTexture();
      this.backgroundBuffer = gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER, this.backgroundBuffer);
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, -1, 1, 1, -1, 1, 1]), gl.STATIC_DRAW);
      this.ready = true;
    }
    async loadTexture(url, slot) {
      const image = new Image();
      image.src = assetURL(url);
      await image.decode();
      const gl = this.gl, texture = gl.createTexture();
      gl.activeTexture(gl.TEXTURE0 + slot);
      gl.bindTexture(gl.TEXTURE_2D, texture);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
      this.textures.set(slot, texture);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
    }
    resize(width, height, ratio) {
      this.width = width;
      this.height = height;
      this.canvas.width = Math.round(width * ratio);
      this.canvas.height = Math.round(height * ratio);
      this.gl.viewport(0, 0, this.canvas.width, this.canvas.height);
    }
    draw(notes, track2, time, chart, speed, flashes2 = [], held = /* @__PURE__ */ new Set(), rules2, palette, background, engine) {
      const gl = this.gl;
      gl.clearColor(0, 0, 0, 0);
      gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT);
      if (!this.ready) return;
      if (background) this.drawBackground(background);
      this.backgroundEffects.draw(time, chart, rules2, engine, this.width, this.height);
      this.trackVFX.draw(time, track2, chart, speed, rules2, engine, { pass: "background" });
      gl.clear(gl.DEPTH_BUFFER_BIT);
      for (const slot of [0, 1]) {
        gl.activeTexture(gl.TEXTURE0 + slot);
        gl.bindTexture(gl.TEXTURE_2D, this.textures.get(slot));
      }
      if (this.layoutNotes !== notes || this.layoutTrack !== track2 || this.layoutSpeed !== speed) {
        this.layoutNotes = notes;
        this.layoutTrack = track2;
        this.layoutSpeed = speed;
        this.layout = buildNoteLayout(notes, track2, speed, rules2.interactionSpacingLaneWidthFraction, (b) => stepValue(chart.travelModifiers, b));
      }
      this.switches.prepare(notes, track2, chart, speed, engine, this.layout);
      this.drawTrack(track2, flashes2, held, chart, speed, rules2, palette, time, engine);
      for (const slot of [0, 1]) {
        gl.activeTexture(gl.TEXTURE0 + slot);
        gl.bindTexture(gl.TEXTURE_2D, this.textures.get(slot));
      }
      gl.useProgram(this.program);
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_MatrixVP, track2.vp);
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_MatrixV, track2.view);
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_ObjectToWorld, identity7());
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_WorldToObject, identity7());
      gl.uniform4fv(this.u._TrackFadeData, new Float32Array(track2.fadeUniform()));
      const switchNotes = [], switchArrows = [];
      for (const note of notes) {
        if (note.state === "missed") continue;
        const age = time - note.completedAt, finished = note.state === "hit", layout = this.layout.get(note.id);
        if (finished && (age < 0 || age >= rules2.hitFeedback.fadeOutTime)) continue;
        const hitTime = isHold(note) ? note.state === "holding" || finished ? note.time + (note.startDelta || 0) : void 0 : note.completedAt;
        const feedback = sampleNoteHit({ time, hitTime, stopTime: finished ? note.completedAt : void 0, kind: note.kind, holding: note.state === "holding", fadeOutTime: rules2.hitFeedback.fadeOutTime, fadeOutEase: configNoteEaseToNative(rules2.hitFeedback.fadeOutEase), fullTrackWidth: track2.fullWidth, direction: note.direction });
        const fade = feedback.alpha;
        const modifier = stepValue(chart.travelModifiers, note.beat), head = finished ? rules2.snapScoreTypes.includes({ "PERFECT+": 6, PERFECT: 2, GREAT: 3, BAD: 4 }[note.lastResult]) ? track2.perfectProgress : track2.progress(note.completedAt, note.time, modifier, speed) : track2.progress(time, note.time, modifier, speed), tail = track2.progress(time, note.end, modifier, speed);
        if (head < -0.2 || tail > 1.4) continue;
        const h = layout.defaultHeight, half = h / track2.length / 2;
        let front = head + (note.time - layout.start) * layout.rate, back = head - (layout.end - note.time) * layout.rate, name = "Tap_Note_Standard", areas = [[0, 0.17], [0.4, 0.6], [0.83, 1]];
        if (isHold(note)) {
          front = (note.state === "holding" || finished ? track2.perfectProgress : head) + (note.time - layout.start) * layout.rate;
          back = track2.progress(finished ? note.completedAt : time, layout.end, modifier, speed);
          name = hasTailSwipe(note) ? "Tap_Note_HoldandSwipe__newarrow" : "Tap_Note_Hold";
          areas = hasTailSwipe(note) ? [[0, 0.08], [0.2, 0.28], [0.48, 1]] : [[0, 0.215], [0.4, 0.58], [0.8, 1]];
        } else if (note.kind === "swipe") name = "Tap_Note_Plain_newarrow";
        if (isSwitchHold(note)) switchNotes.push(note);
        else {
          this.drawSplineMesh(name, track2, note.lane, back, front, h, areas, 0, 0.9, feedback.bodyColor ?? void 0, fade);
          if (note.checkpoint !== void 0) this.drawSplineMesh(isHold(note) ? "Tap_Note_CP_BoarderHold" : "Tap_Note_CP_Boarder", track2, note.lane, back, front, h, areas, 0, 0.9, feedback.bodyColor ?? [1, 0.82, 0.38, fade]);
          if (feedback.hazeVisible && this.noteVFX) {
            const sourceSize = this.noteVFX.nativeMeshSizes[this.meshes.get(name).raw.meshId];
            const hazeHeight = track2.laneWidth * 0.8999999761581421 * sourceSize.y / sourceSize.z * 1.100000023841858, center = head;
            if (isHold(note)) {
              const offsets = hasTailSwipe(note) ? [0.009999999776482582, 0.20000000298023224] : [-0.10000000149011612, 0];
              const hazeFront = head - offsets[0] * track2.laneWidth / track2.length, hazeBack = tail + offsets[1] * track2.laneWidth / track2.length;
              if (hazeFront > hazeBack) this.drawSplineMesh("OriginalHazeHold", track2, note.lane, hazeBack, hazeFront, hazeHeight, [[0, 0.25], [0.75, 1]], 0, 1, void 0, 1, { haze: true, tint: palette.glow });
            }
            this.drawSplineMesh("OriginalHazeTap", track2, note.lane, center - hazeHeight / track2.length / 2, center + hazeHeight / track2.length / 2, hazeHeight, [], 0, 0.9, void 0, 1, { haze: true, tint: palette.glow });
          }
        }
        if ((note.kind === "swipe" || hasTailSwipe(note)) && (!finished || feedback.arrow?.visible)) {
          const p = hasTailSwipe(note) ? tail : head, angle = { 1: 0, 2: Math.PI, 3: -Math.PI / 2, 4: Math.PI / 2, 5: -Math.PI / 4, 6: Math.PI / 4, 7: Math.PI * 0.75, 8: -Math.PI * 0.75 }[note.direction] || 0;
          if (isSwitchHold(note)) switchArrows.push({ note, p, half, h, angle, arrow: feedback.arrow });
          else {
            const arrow = feedback.arrow, offset = arrow?.offset ?? [0, 0], ap = p - offset[1] / track2.length;
            this.drawSplineMesh("UpArrow", track2, note.endLane ?? note.lane, ap - half * 0.6, ap + half * 0.6, h * 0.6, [], angle, 0.6, void 0, arrow?.alpha ?? 1, { across: offset[0] });
            if (feedback.hazeVisible && this.noteVFX) this.drawSplineMesh("OriginalHazeArrow", track2, note.endLane ?? note.lane, p - half * 0.9, p + half * 0.9, h * 0.9, [], angle, 0.9, void 0, 1, { haze: true, arrow: true, tint: palette.glow });
          }
        }
      }
      const switchPasses = switchArrows.filter(({ note }) => note.startResult === void 0 || engine.debugTileHitAnimation === false).map(({ note }) => ({ queue: 3052, draw: () => this.drawSwitchArrowHaze(note, track2, time, chart, speed, palette) }));
      this.switches.draw(switchNotes, track2, time, chart, speed, rules2, palette, switchPasses);
      const switchFrame = this.switches.lastFrame;
      this.canvas.dataset.switchRenderer = switchFrame.mode;
      this.canvas.dataset.switchOverlapPairs = String(switchFrame.overlapPairs);
      this.canvas.dataset.switchDepthDraws = String(switchFrame.depthDraws);
      this.canvas.dataset.switchFragmentDepth = String(switchFrame.fragmentDepth);
      gl.useProgram(this.program);
      for (const slot of [0, 1]) {
        gl.activeTexture(gl.TEXTURE0 + slot);
        gl.bindTexture(gl.TEXTURE_2D, this.textures.get(slot));
      }
      for (const { note, arrow } of switchArrows) this.drawSwitchArrow(note, track2, time, chart, speed, arrow);
      this.particles.draw(time, notes, track2, chart, speed, rules2, engine);
      this.trackVFX.draw(time, track2, chart, speed, rules2, engine, { pass: "track" });
      const viewport = { width: this.width, height: this.height, yFraction: rules2.accuracyFeedbackYFraction };
      if (engine.hudVFX) {
        this.hudSprites.drawShading(engine.hudVFX, viewport);
        this.accuracyText.draw({ ...engine.hudVFX, ...viewport });
        if (engine.deviceFeatures.uiFeedbackAnimations !== false) this.hudSprites.drawPulse(engine.hudVFX, viewport);
      }
      this.hudSprites.drawCheckpoint(this.particles.checkpointSprites || [], viewport);
    }
    drawBackground(canvas2) {
      const gl = this.gl;
      gl.useProgram(this.backgroundProgram);
      gl.disable(gl.DEPTH_TEST);
      gl.disable(gl.BLEND);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.backgroundTexture);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, canvas2);
      for (const [parameter, value] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, parameter, value);
      gl.uniform1i(gl.getUniformLocation(this.backgroundProgram, "image"), 0);
      const a = gl.getAttribLocation(this.backgroundProgram, "position");
      gl.bindBuffer(gl.ARRAY_BUFFER, this.backgroundBuffer);
      gl.enableVertexAttribArray(a);
      gl.vertexAttribPointer(a, 2, gl.FLOAT, false, 0, 0);
      gl.drawArrays(gl.TRIANGLES, 0, 6);
      gl.enable(gl.BLEND);
      gl.enable(gl.DEPTH_TEST);
    }
    drawTrack(track2, flashes2, held, chart, speed, rules2, palette, time, engine) {
      const gl = this.gl, u = this.trackU;
      gl.useProgram(this.trackProgram);
      gl.disable(gl.DEPTH_TEST);
      gl.uniform4fv(u["hlslcc_mtx4x4unity_ObjectToWorld[0]"], identity7());
      gl.uniform4fv(u["hlslcc_mtx4x4unity_MatrixVP[0]"], track2.vp);
      gl.uniform4fv(u._TrackFadeData, new Float32Array(track2.fadeUniform()));
      gl.uniform4f(u._TrackBendData, 1e8, 1e8, 1e8, 1e8);
      gl.uniform2f(u._TrackBendDirection, 0, 0);
      gl.uniform4f(u._MainTex_ST, 1, 1, 0, 0);
      const positions = [], uvs = [], colors = [];
      const quad = (a, b, left = -track2.fullWidth / 2, right = track2.fullWidth / 2, colorAt = () => [1, 1, 1, 1], uvRect = null) => {
        for (const [p2, x, tx, ty] of [[a, left, 0, 1], [b, left, 0, 0], [a, right, 1, 1], [a, right, 1, 1], [b, left, 0, 0], [b, right, 1, 0]]) {
          const q2 = track2.point(p2, track2.centerLane ?? 1, x);
          positions.push(q2.x, q2.y, q2.z);
          uvs.push(...uvRect ? [uvRect[0] + tx * (uvRect[2] - uvRect[0]), uvRect[1] + ty * (uvRect[3] - uvRect[1])] : [tx, 1 - p2]);
          colors.push(...colorAt(p2));
        }
      };
      const flush = (slot) => {
        gl.uniform1i(u._MainTex, slot);
        for (const [i, name, size, data] of [[0, "in_POSITION0", 3, positions], [1, "in_TEXCOORD0", 2, uvs], [2, "in_COLOR0", 4, colors]]) {
          gl.bindBuffer(gl.ARRAY_BUFFER, this.trackBuffers[i]);
          gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(data), gl.DYNAMIC_DRAW);
          gl.enableVertexAttribArray(this.trackA[name]);
          gl.vertexAttribPointer(this.trackA[name], size, gl.FLOAT, false, 0, 0);
        }
        gl.drawArrays(gl.TRIANGLES, 0, positions.length / 3);
        positions.length = uvs.length = colors.length = 0;
      };
      for (let i = 1; i < track2.points.length; i++) {
        const a = track2.points[i - 1].distance / track2.length, b = track2.points[i].distance / track2.length, color3 = (p2) => {
          const t = p2 < 0.7 ? 1 : (1 - p2) / 0.3;
          return [0.3294118 + 0.6705882 * t, 0.3294118 + 0.6705882 * t, 0.3529412 + 0.6470588 * t, 1];
        };
        if ((track2.laneCount ?? 3) === 3) quad(a, b, void 0, void 0, color3);
        else for (let lane = 0; lane < track2.laneCount; lane++) quad(a, b, -track2.fullWidth / 2 + lane * track2.laneWidth, -track2.fullWidth / 2 + (lane + 1) * track2.laneWidth, color3, [1 / 3, 1 - b, 2 / 3, 1 - a]);
      }
      flush(2);
      this.trackEqualizer.draw(time, track2, chart, rules2, engine);
      gl.useProgram(this.trackProgram);
      gl.disable(gl.DEPTH_TEST);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      for (let lane = 0; lane < flashes2.length; lane++) {
        const state2 = flashes2[lane];
        if (!state2 || typeof state2 !== "object") continue;
        const sample = sampleLaneFeedback(state2, time);
        if (!sample.visible) continue;
        const index = sample.lane ?? lane;
        const range = this.noteVFX.laneFeedback.normal, start = range.settings.startSplineProgress, end = range.settings.endSplineProgress;
        for (let i = 1; i < track2.points.length; i++) {
          const a = Math.max(start, track2.points[i - 1].distance / track2.length), b = Math.min(end, track2.points[i].distance / track2.length);
          if (a < b) quad(a, b, -track2.fullWidth / 2 + index * track2.laneWidth, -track2.fullWidth / 2 + (index + 1) * track2.laneWidth, () => sample.color, [0, (end - b) / (end - start), 1, (end - a) / (end - start)]);
        }
      }
      if (positions.length) {
        gl.activeTexture(gl.TEXTURE4);
        gl.bindTexture(gl.TEXTURE_2D, this.textures.get(4));
        flush(4);
      }
      gl.activeTexture(gl.TEXTURE4);
      gl.bindTexture(gl.TEXTURE_2D, this.whiteTexture);
      const p = track2.perfectProgress, target = this.visuals.target;
      const sprite = (width, height, definition, slot, tint) => {
        const [sw, sh] = definition.rect, [bl, bb, br, bt] = definition.border, ppu = 768 / track2.fullWidth;
        const left = Math.min(bl / ppu, width / 2), right = Math.min(br / ppu, width / 2), bottom = Math.min(bb / ppu, height / 2), top = Math.min(bt / ppu, height / 2);
        const xs = [-width / 2, -width / 2 + left, width / 2 - right, width / 2], ys = [p + height / 2 / track2.length, p + (height / 2 - bottom) / track2.length, p - (height / 2 - top) / track2.length, p - height / 2 / track2.length];
        const us = [0, bl / sw, 1 - br / sw, 1], vs = [0, bb / sh, 1 - bt / sh, 1], c = tint ? Object.fromEntries(["r", "g", "b", "a"].map((k, i) => [k, tint[i]])) : definition.tint;
        for (let y = 0; y < 3; y++) for (let x = 0; x < 3; x++) if (xs[x + 1] > xs[x] && ys[y] > ys[y + 1]) quad(ys[y + 1], ys[y], xs[x], xs[x + 1], () => [c.r, c.g, c.b, c.a], [us[x], vs[y], us[x + 1], vs[y + 1]]);
        flush(slot);
      };
      const speedWorld = track2.length * track2.perfectProgress / (speed * stepValue(chart.travelModifiers, 0));
      const barHeight = rules2.defaultTargetAreaFractions[2] * stepValue(chart.tapAreaModifiers, 0) * rules2.hitAreaDefaultTime * speedWorld + track2.laneWidth * target.perfectZoneExtraHeightFractionOfLaneWidth;
      sprite(track2.fullWidth * target.indentFractionOfTrackWidth, track2.laneWidth * track2.config.interactionVisualAreaHeightToWidthRatio * target.indentHeightMultipler, this.visuals.targetSprites.PerfectIndentSpriteMesh, 5);
      sprite(track2.fullWidth * target.perfectZoneFractionOfTrackWidth, barHeight, this.visuals.targetSprites.PerfectBarSpriteMesh, 3, palette.perfectBar);
      const textWidth = track2.fullWidth * target.perfectZoneTextFractionOfTrackWidth, textDef = this.visuals.targetSprites.PerfectTextSpriteMesh;
      sprite(textWidth, textWidth * textDef.rect[1] / textDef.rect[0], textDef, 6, palette.perfectText);
      this.targetText.draw(track2, palette.perfectText);
      gl.enable(gl.DEPTH_TEST);
    }
    async loadNoteVFX() {
      const gl = this.gl, m = this.noteVFX = await (await fetch("assets/visuals/note-vfx/manifest.json")).json(), shader = m.shaders["699"];
      await this.loadTexture(m.laneFeedback.normal.spriteUrl, 4);
      const sources = await Promise.all([shader.webglVertex, shader.webglFragment].map((url) => fetch(url).then((r) => r.text())));
      this.hazeProgram = gl.createProgram();
      for (let i = 0; i < 2; i++) {
        const s = gl.createShader(i ? gl.FRAGMENT_SHADER : gl.VERTEX_SHADER);
        gl.shaderSource(s, sources[i]);
        gl.compileShader(s);
        if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
        gl.attachShader(this.hazeProgram, s);
      }
      gl.linkProgram(this.hazeProgram);
      if (!gl.getProgramParameter(this.hazeProgram, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.hazeProgram));
      this.hazeU = Object.fromEntries(["hlslcc_mtx4x4unity_ObjectToWorld[0]", "hlslcc_mtx4x4unity_MatrixVP[0]", "_TrackFadeData", "_TrackBendData", "_TrackBendDirection", "_MainTex_ST", "_TintColor", "_AdditiveScale", "_MainTex"].map((n) => [n, gl.getUniformLocation(this.hazeProgram, n)]));
      this.hazeA = Object.fromEntries(["in_POSITION0", "in_COLOR0", "in_TEXCOORD0"].map((n) => [n, gl.getAttribLocation(this.hazeProgram, n)]));
      for (const [name, id] of [["OriginalHazeTap", "617"], ["OriginalHazeHold", "618"], ["OriginalHazeArrow", "616"]]) {
        const source = m.meshes[id], raw = { ...source, normals: source.normals ?? source.vertices.map(() => [0, 1, 0]) }, mesh = { raw, count: raw.indices.length, minX: raw.bounds.min[0], rangeX: raw.bounds.max[0] - raw.bounds.min[0], positions: new Float32Array(raw.vertices.length * 3), normals: new Float32Array(raw.normals.length * 3) };
        for (const [key, data] of [["position", raw.vertices], ["normal", raw.normals], ["uv", raw.uv]]) {
          mesh[key] = gl.createBuffer();
          gl.bindBuffer(gl.ARRAY_BUFFER, mesh[key]);
          gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(data.flat()), gl.STATIC_DRAW);
        }
        mesh.index = gl.createBuffer();
        gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.index);
        gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(raw.indices), gl.STATIC_DRAW);
        this.meshes.set(name, mesh);
      }
      this.hazeTextures = {};
      await Promise.all([9, 10].map(async (id) => {
        const material = m.materials[String(id)], texture = m.textures[material.textures._MainTex.texture], image = new Image();
        image.src = assetURL(texture.url);
        await image.decode();
        const t = this.hazeTextures[id] = gl.createTexture();
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, t);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
        for (const [p, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, p, v);
      }));
    }
    drawSwitchArrow(note, track2, time, chart, speed, feedback) {
      const gl = this.gl, mesh = this.meshes.get("UpArrow");
      if (!mesh || !note.switchPath) return;
      const geometry2 = buildSwitchArrowGeometry(mesh.raw, track2, note.switchPath, note, time, feedback, { normalizedSpeed: nativeTrackSpeeds(track2, stepValue(chart.travelModifiers, note.beat), speed).normalizedSpeed });
      const globals = nativeTrackShaderUniforms(track2);
      gl.useProgram(this.program);
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_ObjectToWorld, geometry2.objectToWorld);
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_WorldToObject, geometry2.worldToObject);
      gl.uniform4fv(this.u._TrackBendData, globals.bendData);
      gl.uniform2fv(this.u._TrackBendDirection, globals.bendDirection);
      gl.uniform4fv(this.u._TrackFadeData, globals.fadeData);
      for (const slot of [0, 1]) {
        gl.activeTexture(gl.TEXTURE0 + slot);
        gl.bindTexture(gl.TEXTURE_2D, this.textures.get(slot));
      }
      for (const [key, data] of [["position", geometry2.vertices], ["normal", geometry2.normals]]) {
        gl.bindBuffer(gl.ARRAY_BUFFER, mesh[key]);
        gl.bufferData(gl.ARRAY_BUFFER, data, gl.DYNAMIC_DRAW);
      }
      for (const [name, key, size] of [["in_POSITION0", "position", 3], ["in_NORMAL0", "normal", 3], ["in_TEXCOORD0", "uv", 2]]) {
        const a = this.a[name];
        if (a < 0) continue;
        gl.bindBuffer(gl.ARRAY_BUFFER, mesh[key]);
        gl.enableVertexAttribArray(a);
        gl.vertexAttribPointer(a, size, gl.FLOAT, false, 0, 0);
      }
      const hitAnimation = note.startResult !== void 0 && this.switches.engine.debugTileHitAnimation !== false, channel2 = hitAnimation ? 0 : 1;
      gl.uniform1f(this.u._SolidColorOverride, hitAnimation ? 1 : 0);
      gl.uniform4f(this.u._SolidColor, channel2, channel2, channel2, geometry2.alpha);
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.enable(gl.CULL_FACE);
      gl.cullFace(gl.BACK);
      gl.frontFace(gl.CW);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.index);
      gl.drawElements(gl.TRIANGLES, mesh.count, gl.UNSIGNED_SHORT, 0);
      gl.enable(gl.DEPTH_TEST);
      gl.depthMask(true);
      gl.disable(gl.CULL_FACE);
      gl.frontFace(gl.CCW);
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_ObjectToWorld, identity7());
      gl.uniform4fv(this.u.hlslcc_mtx4x4unity_WorldToObject, identity7());
      gl.uniform4f(this.u._TrackBendData, 1e8, 1e8, 1e8, 1e8);
      gl.uniform2f(this.u._TrackBendDirection, 0, 0);
    }
    drawSwitchArrowHaze(note, track2, time, chart, speed, palette) {
      const gl = this.gl, mesh = this.meshes.get("OriginalHazeArrow"), u = this.hazeU, a = this.hazeA;
      if (!mesh || !note.switchPath) return;
      const geometry2 = buildSwitchArrowHazeGeometry(mesh.raw, track2, note.switchPath, note, time, { normalizedSpeed: nativeTrackSpeeds(track2, stepValue(chart.travelModifiers, note.beat), speed).normalizedSpeed }), globals = nativeTrackShaderUniforms(track2);
      gl.useProgram(this.hazeProgram);
      gl.uniform4fv(u["hlslcc_mtx4x4unity_ObjectToWorld[0]"], geometry2.objectToWorld);
      gl.uniform4fv(u["hlslcc_mtx4x4unity_MatrixVP[0]"], track2.vp);
      gl.uniform4fv(u._TrackBendData, globals.bendData);
      gl.uniform2fv(u._TrackBendDirection, globals.bendDirection);
      gl.uniform4fv(u._TrackFadeData, globals.fadeData);
      gl.uniform4f(u._MainTex_ST, 1, 1, 0, 0);
      gl.uniform4fv(u._TintColor, palette.glow);
      gl.uniform1f(u._AdditiveScale, 2);
      gl.uniform1i(u._MainTex, 0);
      gl.activeTexture(gl.TEXTURE0);
      gl.bindTexture(gl.TEXTURE_2D, this.hazeTextures[9]);
      gl.bindBuffer(gl.ARRAY_BUFFER, mesh.position);
      gl.bufferData(gl.ARRAY_BUFFER, geometry2.vertices, gl.DYNAMIC_DRAW);
      for (const [name, key, size] of [["in_POSITION0", "position", 3], ["in_TEXCOORD0", "uv", 2]]) {
        const location = a[name];
        if (location < 0) continue;
        gl.bindBuffer(gl.ARRAY_BUFFER, mesh[key]);
        gl.enableVertexAttribArray(location);
        gl.vertexAttribPointer(location, size, gl.FLOAT, false, 0, 0);
      }
      if (a.in_COLOR0 >= 0) {
        gl.disableVertexAttribArray(a.in_COLOR0);
        gl.vertexAttrib4f(a.in_COLOR0, 1, 1, 1, 1);
      }
      gl.disable(gl.DEPTH_TEST);
      gl.depthMask(false);
      gl.disable(gl.CULL_FACE);
      gl.colorMask(true, true, true, false);
      gl.blendFunc(gl.SRC_ALPHA, gl.ONE);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.index);
      gl.drawElements(gl.TRIANGLES, mesh.count, gl.UNSIGNED_SHORT, 0);
    }
    drawSplineMesh(name, track2, lane, back, front, defaultHeight, areas, angle = 0, widthScale = 0.9, color3, alpha = 1, fx = {}) {
      const gl = this.gl, mesh = this.meshes.get(name);
      if (!mesh) return;
      const haze = fx.haze && this.hazeProgram, a = haze ? this.hazeA : this.a, u = haze ? this.hazeU : this.u;
      gl.useProgram(haze ? this.hazeProgram : this.program);
      if (haze) {
        gl.disable(gl.DEPTH_TEST);
        gl.depthMask(false);
        gl.blendFunc(gl.SRC_ALPHA, gl.ONE);
        gl.colorMask(true, true, true, false);
        gl.uniform4fv(u["hlslcc_mtx4x4unity_ObjectToWorld[0]"], identity7());
        gl.uniform4fv(u["hlslcc_mtx4x4unity_MatrixVP[0]"], track2.vp);
        gl.uniform4fv(u._TrackFadeData, new Float32Array(track2.fadeUniform()));
        gl.uniform4f(u._TrackBendData, 1e8, 1e8, 1e8, 1e8);
        gl.uniform2f(u._TrackBendDirection, 0, 0);
        gl.uniform4f(u._MainTex_ST, 1, 1, 0, 0);
        gl.uniform4fv(u._TintColor, fx.tint || [1, 1, 1, 1]);
        gl.uniform1f(u._AdditiveScale, 2);
        gl.uniform1i(u._MainTex, 0);
        gl.activeTexture(gl.TEXTURE0);
        gl.bindTexture(gl.TEXTURE_2D, this.hazeTextures[fx.arrow ? 9 : 10]);
        if (a.in_COLOR0 >= 0) {
          gl.disableVertexAttribArray(a.in_COLOR0);
          gl.vertexAttrib4f(a.in_COLOR0, 1, 1, 1, alpha);
        }
      } else for (const slot of [0, 1]) {
        gl.activeTexture(gl.TEXTURE0 + slot);
        gl.bindTexture(gl.TEXTURE_2D, this.textures.get(slot));
      }
      const settings = this.visuals.noteMeshes[name];
      if (settings) {
        areas = settings.dontStretchAreas;
        widthScale = settings.widthScale;
      }
      const span = (front - back) * track2.length, fixed = areas.reduce((sum, [a2, b]) => sum + b - a2, 0), base = Math.min(defaultHeight * mesh.rangeX, span), stretch = (span - base * fixed) / Math.max(1e-6, 1 - fixed);
      const map = (t) => {
        let pos = 0, cursor = 0;
        for (const [a2, b] of areas) {
          if (t < a2) return pos + (t - cursor) * stretch;
          pos += (a2 - cursor) * stretch;
          if (t <= b) return pos + (t - a2) * base;
          pos += (b - a2) * base;
          cursor = b;
        }
        return pos + (t - cursor) * stretch;
      };
      for (let i = 0; i < mesh.raw.vertices.length; i++) {
        const v = mesh.raw.vertices[i], normal2 = mesh.raw.normals[i];
        const zRange = mesh.rangeZ ?? (mesh.rangeZ = Math.max(...mesh.raw.vertices.map((v2) => v2[2])) - Math.min(...mesh.raw.vertices.map((v2) => v2[2]))), uniformScale = track2.laneWidth * widthScale / zRange;
        let along = map((v[0] - mesh.minX) / mesh.rangeX), across = v[2] * uniformScale;
        if (angle) {
          const a2 = along - span / 2;
          along = span / 2 + a2 * Math.cos(angle) - across * Math.sin(angle);
          across = a2 * Math.sin(angle) + across * Math.cos(angle);
        }
        const p = track2.point(front - along / track2.length, lane, across + (fx.across || 0), v[1] * uniformScale);
        mesh.positions.set([p.x, p.y, p.z], i * 3);
        const nx = normal2[2], ny = -normal2[0] * p.dy + normal2[1] * p.ny, nz = -normal2[0] * p.dz + normal2[1] * p.nz;
        mesh.normals.set([nx, ny, nz], i * 3);
      }
      for (const [key, data] of [["position", mesh.positions], ["normal", mesh.normals]]) {
        gl.bindBuffer(gl.ARRAY_BUFFER, mesh[key]);
        gl.bufferData(gl.ARRAY_BUFFER, data, gl.DYNAMIC_DRAW);
      }
      for (const [attribute, property, size] of [["in_POSITION0", "position", 3], ["in_NORMAL0", "normal", 3], ["in_TEXCOORD0", "uv", 2]]) {
        const location = a[attribute];
        if (location === void 0 || location < 0) continue;
        gl.bindBuffer(gl.ARRAY_BUFFER, mesh[property]);
        gl.enableVertexAttribArray(location);
        gl.vertexAttribPointer(location, size, gl.FLOAT, false, 0, 0);
      }
      if (!haze) {
        gl.uniform1f(this.u._SolidColorOverride, color3 ? 1 : 0);
        gl.uniform4fv(this.u._SolidColor, color3 || [1, 1, 1, alpha]);
      }
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.index);
      gl.drawElements(gl.TRIANGLES, mesh.count, gl.UNSIGNED_SHORT, 0);
      if (haze) {
        gl.enable(gl.DEPTH_TEST);
        gl.depthMask(true);
        gl.colorMask(true, true, true, true);
        gl.blendFunc(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA);
      }
    }
  };

  // TuneTown/Resources/RhythmReference/native-device-profiles.mjs
  function resolveDeviceFeatures(manifest, options = {}) {
    const { profileId = "Default", forceBasicSwitchHolds = false } = options;
    if (profileId !== null && !manifest.profiles[profileId]) throw new RangeError(`Unknown original device profile ${profileId}`);
    const defaultTemplate = Object.hasOwn(options, "defaultTemplate") ? options.defaultTemplate : profileId === null ? manifest.generatedFallback : manifest.profiles[profileId].flamingo;
    const activeTemplate = Object.hasOwn(options, "activeTemplate") ? options.activeTemplate : defaultTemplate;
    const t = activeTemplate ?? defaultTemplate;
    const value = (key, noTemplate) => t ? t[key] : noTemplate;
    const whizzbangLevel = value("whizzbangLevel", 0), maxWhizz = value("maxWhizzBangsPerFrame", 0), textureQuality = value("textureQuality", 0);
    return {
      profileId,
      gameLowPolyWaves: value("gameLowPolyWaves", true),
      liquidGradient: value("liquidGradient", true),
      gameTrackVfx: value("gameTrackVfx", true),
      gameTileVfx: value("gameTileVfx", true),
      gameTrackEqualizers: value("gameTrackEqualizers", true),
      gameHudEqualizers: value("gameHudEqualizers", true),
      uiFeedbackAnimations: value("uiFeedbackAnimations", true),
      uiBlur: value("uiBlur", true),
      basicSwitchHolds: forceBasicSwitchHolds || !activeTemplate?.switchHoldScaling || !!activeTemplate.switchHoldScaling.basicSwitchHolds,
      fps: value("fps", 60),
      menuFps: value("menuFps", 60),
      vSync: value("vSync", 0),
      menuVSync: value("menuVSync", 0),
      antiAliasing: value("antiAliasing", 0),
      anisotropicTextures: value("anisotropicTextures", 0),
      textureQuality,
      textureQualityScale: [1, 0.5, 0.25, 0.125][textureQuality] ?? 1,
      targetDpi: value("targetDpi", -1),
      setAndroidNativeRefreshRate: value("setAndroidNativeRefreshRate", false),
      fallbackFonts: !!activeTemplate?.fallbackFonts,
      minimumFrameTime: value("minimumFrameTime", 0),
      equaliserSimplification: value("equaliserSimplification", 1),
      whizzbangLevel,
      whizzbangsEnabled: whizzbangLevel !== 2,
      maxWhizzBangsPerFrame: maxWhizz > 0 ? maxWhizz : 50,
      menuEffectiveFps: t && t.menuFps > 0 ? t.menuFps : value("fps", 60),
      menuEffectiveVSync: t && t.menuFps > 0 ? t.menuVSync : value("vSync", 0)
    };
  }

  // TuneTown/Resources/RhythmReference/native-feedback-labels.mjs
  var scoreTypes = { "PERFECT+": 6, PERFECT: 2, GREAT: 3, BAD: 4, MISS: 1 };
  function resolveFeedbackLabel(manifest, { result, scoreType = scoreTypes[result], timing = 0, accurate = false, locale = "en" } = {}) {
    const row = accurate && manifest.accuracy[String(scoreType)] || manifest.normal[String(scoreType)];
    if (!row) return null;
    const translationId = timing === 1 ? row.lateTranslation : row.earlyTranslation, text = manifest.translations[translationId]?.[locale];
    if (text === void 0) return null;
    return { text, characterSpacing: row.characterSpacing, bonus: Number(scoreType) === 6, translationId, scoreType: Number(scoreType) };
  }

  // TuneTown/Resources/RhythmReference/tunetown-state.mjs
  var visualJudgment = (result) => ({ perfect: "PERFECT+", great: "PERFECT", good: "GREAT", okay: "GREAT", miss: "MISS" })[result];
  var finite = (v) => typeof v === "number" && Number.isFinite(v);
  var clamp11 = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
  var requireValue = (condition, message) => {
    if (!condition) throw new TypeError(message);
  };
  var hex2 = (value) => /^#[0-9a-f]{6}$/i.test(value || "") ? value : "#766BFF";
  var shade = (value, scale2) => "#" + value.slice(1).match(/../g).map((x) => Math.round(parseInt(x, 16) * scale2).toString(16).padStart(2, "0")).join("");
  var TuneTownVisualState = class {
    constructor(rules2) {
      this.rules = rules2;
      this.generation = null;
      this.sequence = -1;
      this.state = "idle";
    }
    configure(message, now2 = 0) {
      requireValue(message?.type === "configure", "Expected configure message");
      requireValue(Number.isSafeInteger(message.generation) && message.generation >= 0 || typeof message.generation === "string" && message.generation.length > 0, "Invalid generation");
      const source = message.chart, laneCount = message.laneCount ?? 4;
      requireValue(Number.isInteger(laneCount) && laneCount >= 1 && laneCount <= 8, "Invalid lane count");
      requireValue(source && Array.isArray(source.notes) && source.notes.length > 0 && source.notes.length <= 2e4, "Chart has no usable notes");
      const ids = /* @__PURE__ */ new Set(), bpm = finite(source.bpm) && source.bpm > 0 ? source.bpm : 120;
      const notes = source.notes.map((n, index) => {
        requireValue(Number.isSafeInteger(n.id) && !ids.has(n.id), "Invalid or duplicate note id");
        ids.add(n.id);
        requireValue(Number.isInteger(n.lane) && n.lane >= 0 && n.lane < laneCount, "Invalid chart lane");
        requireValue(finite(n.time) && n.time >= 0 && finite(n.end) && n.end >= n.time, "Invalid note timing");
        requireValue(n.kind === "tap" || n.kind === "hold", "Unsupported rewarded chart note type");
        return { ...n, beat: n.time * bpm / 60, endBeat: n.end * bpm / 60, sourceOrder: index, copySize: 0, state: "pending", halfWindow: 0.15 };
      });
      const color3 = hex2(source.color), dark = shade(color3, 0.12), difficultyId = 5;
      this.generation = message.generation;
      this.sequence = -1;
      this.laneCount = laneCount;
      this.chart = {
        id: "tunetown-" + message.generation,
        title: String(source.title ?? ""),
        artist: String(source.artist ?? ""),
        color: color3,
        bpm,
        difficultyId,
        deluxe: false,
        duration: Math.max(finite(source.duration) ? source.duration : 0, ...notes.map((n) => n.end)),
        notes,
        travelModifiers: [],
        tapAreaModifiers: [],
        visualImpacts: [],
        // TuneTown supplies one album tint rather than PortraitRhythm's authored palette.
        backgroundGradient: { colors: [{ time: 0, color: color3 }, { time: 1, color: dark }], alphas: [{ time: 0, alpha: 1 }, { time: 1, alpha: 1 }] },
        streakColors: Array.from({ length: 4 }, (_, i) => ({ glow: color3, vfx: i > 1 ? color3 : "#FFFFFF", whizzbang: color3, speaker: dark, perfectBar: i > 1 ? dark : "#FFFFFF", inverted: i > 1 })),
        source: { integration: "TuneTown native chart; original rendering assets" }
      };
      this.notes = notes;
      this.noteById = new Map(notes.map((n) => [n.id, n]));
      this.state = "prepared";
      this.time = 0;
      this.receivedAt = now2;
      this.engine = { notes, score: 0, combo: 0, maxCombo: 0, accuracy: 0, tierIndex: -1, streakEvents: [], starHits: /* @__PURE__ */ new Set(), held: /* @__PURE__ */ new Set(), touches: /* @__PURE__ */ new Map(), autoplay: false, debugTileVfx: true, debugTileHitAnimation: true };
      this.seenJudgments = /* @__PURE__ */ new Set();
      this.latestJudgmentID = -1;
      this.pendingJudgments = [];
      return this;
    }
    acceptFrame(frame, now2 = 0) {
      if (frame?.type !== "frame" || frame.generation !== this.generation || !Number.isSafeInteger(frame.sequence) || frame.sequence <= this.sequence) return false;
      requireValue(finite(frame.time), "Invalid frame clock");
      requireValue(["idle", "prepared", "countdown", "running", "paused", "finished", "failed"].includes(frame.state), "Invalid session state");
      requireValue(Array.isArray(frame.notes), "Missing native note states");
      for (const n of frame.notes) {
        requireValue(this.noteById.has(n.id), "Unknown native note id");
        requireValue(["pending", "holding", "hit", "missed"].includes(n.state), "Invalid native note state");
        for (const key of ["hitTime", "completedAt"]) requireValue(n[key] == null || finite(n[key]), "Invalid native note timestamp");
      }
      for (const key of ["score", "combo", "maxCombo", "accuracy"]) requireValue(finite(frame[key]) && frame[key] >= 0, "Invalid native " + key);
      this.sequence = frame.sequence;
      this.time = frame.time;
      this.receivedAt = now2;
      this.state = frame.state;
      for (const source of frame.notes) {
        const n = this.noteById.get(source.id);
        n.state = source.state;
        if (source.hitTime != null) {
          n.startDelta = source.hitTime - n.time;
          n.startResult = visualJudgment(source.result) || "PERFECT+";
        }
        if (source.completedAt != null) n.completedAt = source.completedAt;
        if (source.result) n.lastResult = visualJudgment(source.result);
      }
      const engine = this.engine, oldCombo = engine.combo;
      for (const key of ["score", "combo", "maxCombo", "accuracy"]) engine[key] = frame[key];
      engine.held = new Set((frame.held || []).filter((lane) => Number.isInteger(lane) && lane >= 0 && lane < this.laneCount));
      const eq = Array.isArray(frame.eq) && frame.eq.length === 8 ? frame.eq.map((v) => finite(v) ? v : 0) : Array(8).fill(0);
      engine.visualizerEQ = { meters8: eq };
      const tiers = this.rules.streakMilestones[this.chart.difficultyId] || [];
      let tier = -1;
      for (let i = 0; i < tiers.length; i++) if (engine.combo >= tiers[i].count) tier = i;
      if (tier !== engine.tierIndex) {
        const oldTier = engine.tierIndex;
        engine.tierIndex = tier;
        engine.streakEvents.push({ time: frame.time, index: tier });
        if (tier > oldTier) this.chart.visualImpacts.push({ time: frame.time, ids: [4] });
      }
      const incoming = Array.isArray(frame.judgments) ? frame.judgments : [];
      for (const event of incoming) {
        if (!Number.isSafeInteger(event.id) || this.seenJudgments.has(event.id) || !this.noteById.has(event.noteId) || !finite(event.time) || !finite(event.delta)) continue;
        const result = visualJudgment(event.result);
        if (!result) continue;
        const note = this.noteById.get(event.noteId);
        if (event.lane !== note.lane) continue;
        this.seenJudgments.add(event.id);
        this.latestJudgmentID = Math.max(this.latestJudgmentID, event.id);
        this.pendingJudgments.push({ ...event, result, note, streakAction: result === "MISS" ? oldCombo > 0 ? "reduce" : "clear" : "update" });
      }
      return true;
    }
    drainJudgments() {
      return this.pendingJudgments.splice(0);
    }
    renderTime(now2) {
      const advancing = this.state === "running" || this.state === "countdown";
      return this.time + (advancing ? clamp11(now2 - this.receivedAt, 0, 0.1) : 0);
    }
  };

  // TuneTown/Resources/RhythmReference/tunetown-bridge.mjs
  var canvas = document.querySelector("#game");
  var status = document.querySelector("#status");
  var score = document.querySelector("#score");
  var accuracy = document.querySelector("#accuracy");
  var progress = document.querySelector("#progress");
  var post = (value) => {
    window.webkit?.messageHandlers?.rhythm?.postMessage(value);
    window.dispatchEvent(new CustomEvent("tunetown-renderer-message", { detail: value }));
  };
  var read = async (url) => {
    const r = await fetch(url);
    if (!r.ok) throw new Error("Missing rhythm asset: " + url);
    return r.json();
  };
  var renderer;
  var state;
  var hud;
  var rules;
  var scene;
  var features;
  var labels;
  var track;
  var flashes;
  var ready = false;
  var failed = false;
  var configurationSerial = 0;
  var frameHandle = 0;
  var now = () => performance.now() / 1e3;
  function fail(error) {
    if (failed) return;
    failed = true;
    ready = false;
    cancelAnimationFrame(frameHandle);
    status.hidden = false;
    status.textContent = "Rhythm graphics could not start. Please retry.";
    canvas.dataset.error = String(error?.message || error);
    post({ type: "error", generation: state?.generation, message: String(error?.message || error) });
  }
  var loaded = (async () => {
    [rules, scene, features, labels] = await Promise.all(["assets/visuals/rules.json", "assets/visuals/effects/scene.json", "assets/visuals/device-profiles.json", "assets/visuals/feedback-labels.json"].map(read));
    const manifest = await read("assets/visuals/hud-vfx/manifest.json");
    hud = new NativeHUDState(manifest);
    renderer = new OriginalNoteRenderer(canvas);
    await renderer.load();
    return renderer;
  })();
  loaded.catch(fail);
  function resize() {
    if (!renderer || !state?.chart) return;
    const rect = canvas.getBoundingClientRect(), width = Math.max(1, rect.width), height = Math.max(1, rect.height);
    renderer.resize(width, height, Math.min(window.devicePixelRatio || 1, 2));
    track = new NativeTrack(rules.track, scene.camera, width, height, state.laneCount);
    document.documentElement.style.setProperty("--dial-size", height * rules.hudCircleHeightFraction + "px");
    document.documentElement.style.setProperty("--dial-y", height * (1 - rules.hudCircleCenterYFraction) + "px");
  }
  async function configure(message) {
    const serial = ++configurationSerial;
    ready = false;
    failed = false;
    await loaded;
    if (serial !== configurationSerial) return;
    state = new TuneTownVisualState(rules).configure(message, now());
    document.querySelector("#hud").style.display = message.nativeHUD === true ? "none" : "flex";
    state.engine.deviceFeatures = resolveDeviceFeatures(features, { profileId: "Default" });
    hud.reset();
    flashes = Array.from({ length: state.laneCount }, (_, lane) => ({ ...createLaneFeedback(), lane }));
    resize();
    ready = true;
    status.hidden = true;
    canvas.dataset.generation = String(state.generation);
    canvas.dataset.lanes = String(state.laneCount);
    canvas.dataset.state = "prepared";
    document.querySelector("#title").textContent = state.chart.title;
    cancelAnimationFrame(frameHandle);
    draw();
    if (!failed) post({ type: "ready", generation: state.generation });
  }
  function receive(message) {
    try {
      if (message?.type === "configure") {
        configure(message).catch(fail);
        return;
      }
      if (!ready || failed || !state || !state.acceptFrame(message, now())) return;
      for (const event of state.drainJudgments()) {
        const { result, note, lane, time, delta } = event, color3 = hud.manifest.scoreColors[SCORE_TYPES[result]];
        if (result !== "MISS" && color3) {
          const flash = note.kind === "hold" ? note.feedbackState ??= flashes[lane] : flashes[lane];
          startLaneFeedback(flash, { time, color: color3.lane, lane, duration: note.state === "holding" ? void 0 : 0.4 });
          if (note.state !== "holding") stopLaneFeedback(flash, time);
        }
        const label = resolveFeedbackLabel(labels, { result, timing: delta > 0 ? 1 : 0 });
        hud.queue({
          result,
          text: label?.text,
          translationKey: label?.translationId,
          characterSpacing: label?.characterSpacing,
          bonus: label?.bonus,
          combo: state.engine.combo,
          showStreak: true,
          streakAction: event.streakAction,
          feedbackAnimations: true
        });
      }
      canvas.dataset.state = state.state;
      canvas.dataset.sequence = String(state.sequence);
      canvas.dataset.judgmentId = String(state.latestJudgmentID);
    } catch (error) {
      fail(error);
    }
  }
  function draw() {
    if (!ready || failed) return;
    try {
      const time = state.renderTime(now()), engine = state.engine, palette = streakPaletteAt(time, state.chart, rules, engine.streakEvents);
      engine.hudVFX = hud.update(now());
      engine.hudVFX.streakColor ??= palette.base;
      engine.animationTime = Math.max(0, time);
      renderer.draw(state.notes, track, time, state.chart, 2, flashes, engine.held, rules, palette, null, engine);
      score.textContent = Math.trunc(engine.score).toLocaleString();
      accuracy.textContent = engine.accuracy.toFixed(1) + "%";
      progress.style.width = Math.max(0, Math.min(100, time / state.chart.duration * 100)) + "%";
      document.querySelector("#combo").textContent = engine.combo > 0 ? engine.combo + " STREAK" : "";
      canvas.dataset.time = time.toFixed(3);
      canvas.dataset.noteCount = String(state.notes.length);
      canvas.dataset.score = String(engine.score);
      if (canvas.dataset.checkedGeneration !== String(state.generation)) {
        const error = renderer.gl.getError();
        canvas.dataset.glError = String(error);
        if (error !== renderer.gl.NO_ERROR) throw new Error("WebGL error " + error);
        canvas.dataset.checkedGeneration = String(state.generation);
      }
      frameHandle = requestAnimationFrame(draw);
    } catch (error) {
      fail(error);
    }
  }
  window.TuneTownPortraitRhythm = Object.freeze({ receive });
  window.addEventListener("resize", resize);
  canvas.addEventListener("webglcontextlost", (event) => {
    event.preventDefault();
    fail(new Error("The graphics context was lost."));
  });
  window.addEventListener("pagehide", () => {
    ready = false;
    cancelAnimationFrame(frameHandle);
  });
  post({ type: "loaded" });
})();
