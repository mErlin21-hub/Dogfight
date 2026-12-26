/**
 * Dogfight Arena — HTML5 Web Edition entry point.
 * Exact 50 Hz fixed-step physics with smooth requestAnimationFrame interpolation,
 * full keyboard + mouse + 4-gamepad support, persistent localStorage preferences,
 * and complete v0.7.0 feature parity.
 */

import { ArenaEffects } from './arenaEffects.js';
import { BotDifficulty, BotPilot } from './botPilot.js';
import {
  ARENA_TWIST_LABELS,
  ArenaTwist,
  CombatAndMatchModel,
  INPUT_NONE,
  MatchPhase,
  PlanePhase,
  VICTORY_MODE_LABELS,
  VictoryMode,
  nextArenaTwist,
  nextVictoryMode,
  teamID,
  teamLabel,
} from './combatModel.js';
import { ARENA_MAP_LABELS, ArenaMap, Mode, nextArenaMap } from './flightModel.js';
import { SKY_THEMES, findSkyTheme, nextSkyTheme } from './skyThemes.js';
import { SoundEngine, panForArenaX } from './soundEngine.js';
import { PLAYER_PRIMARY, VectorRenderer } from './vectorRenderer.js';

const LOGICAL_W = 1280;
const LOGICAL_H = 720;
const FIXED_STEP = 1 / 50;
const PREFS_KEY = 'dogfight_web_prefs_v1';

const SeatKind = Object.freeze({
  KEYS: 'KEYS',
  GAMEPAD: 'GAMEPAD',
  BOT_EASY: 'BOT_EASY',
  BOT_NORMAL: 'BOT_NORMAL',
  BOT_ACE: 'BOT_ACE',
  OUT: 'OUT',
});

const KEY_LAYOUTS = [
  { left: 'KeyA', right: 'KeyD', action: 'KeyW', hint: 'A/D/W' },
  { left: 'ArrowLeft', right: 'ArrowRight', action: 'ArrowUp', hint: '←/→/↑' },
  { left: 'KeyJ', right: 'KeyL', action: 'KeyI', hint: 'J/L/I' },
  { left: 'KeyF', right: 'KeyH', action: 'KeyT', hint: 'F/H/T' },
];

const SCROLL_BLOCK_CODES = new Set([
  'ArrowUp',
  'ArrowDown',
  'ArrowLeft',
  'ArrowRight',
  'Space',
]);

function isSeatActive(kind) {
  return kind !== SeatKind.OUT;
}

function isSeatBot(kind) {
  return (
    kind === SeatKind.BOT_EASY || kind === SeatKind.BOT_NORMAL || kind === SeatKind.BOT_ACE
  );
}

function difficultyForSeat(kind) {
  if (kind === SeatKind.BOT_EASY) return BotDifficulty.EASY;
  if (kind === SeatKind.BOT_ACE) return BotDifficulty.ACE;
  return BotDifficulty.NORMAL;
}

function seatLabel(seatIdx, kind, padIdx) {
  switch (kind) {
    case SeatKind.KEYS:
      return `KEYS (${KEY_LAYOUTS[seatIdx].hint})`;
    case SeatKind.GAMEPAD:
      return `GAMEPAD ${padIdx >= 0 ? padIdx + 1 : seatIdx + 1}`;
    case SeatKind.BOT_EASY:
      return 'AI BOT · EASY';
    case SeatKind.BOT_NORMAL:
      return 'AI BOT · NORMAL';
    case SeatKind.BOT_ACE:
      return 'AI BOT · ACE';
    default:
      return 'OUT TO LUNCH';
  }
}

function roundRect(ctx, x, y, w, h, r) {
  const rr = Math.min(r, w * 0.5, h * 0.5);
  ctx.beginPath();
  ctx.moveTo(x + rr, y);
  ctx.lineTo(x + w - rr, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
  ctx.lineTo(x + w, y + h - rr);
  ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
  ctx.lineTo(x + rr, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
  ctx.lineTo(x, y + rr);
  ctx.quadraticCurveTo(x, y, x + rr, y);
  ctx.closePath();
}

const stageEl = document.getElementById('stage');
const canvas = document.getElementById('game-canvas');
const ctx = canvas.getContext('2d', { alpha: false });
const toolbarEl = document.getElementById('toolbar');
const btnHome = document.getElementById('btn-home');
const btnMute = document.getElementById('btn-mute');
const btnPause = document.getElementById('btn-pause');
const btnControls = document.getElementById('btn-controls');
const btnFullscreen = document.getElementById('btn-fullscreen');
const controlsDialog = document.getElementById('controls-dialog');
const announcerEl = document.getElementById('announcer');

const renderer = new VectorRenderer();
const effects = new ArenaEffects();
const sound = new SoundEngine();
const model = new CombatAndMatchModel(Date.now() & 0xffffffff);
const botPilot = new BotPilot(Date.now() & 0xffffffff);

const reducedMotionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
let reducedMotion = reducedMotionQuery.matches;
reducedMotionQuery.addEventListener?.('change', (ev) => {
  reducedMotion = ev.matches;
});

let screen = 'TITLE'; // 'TITLE' | 'LOBBY' | 'PLAYING'
let paused = false;
let demoFrozen = false;
let skyTheme = SKY_THEMES[0];
let arenaMap = ArenaMap.AIRFIELD;
let seatKinds = [SeatKind.KEYS, SeatKind.BOT_NORMAL, SeatKind.OUT, SeatKind.OUT];
let seatPadIndex = [-1, -1, -1, -1];
const sessionWins = [0, 0, 0, 0];
let lobbyFocus = 11;
let hoverRow = -1;
const lobbyHitRects = []; // { focus, x, y, w, h }

const pressedKeys = new Set();
const connectedPadIndices = [];
const prevPadButtons = new Map();
let lastPadNavX = 0;
let lastPadNavY = 0;
let lastPadNavMs = 0;

let simAcc = 0;
let simTick = 0;
let pulsePhase = 0;
let prevPlanes = null;
let loopRunning = false;
let rafId = 0;
let lastFrameMs = 0;
let pageHidden = document.hidden;
let containerSkipped = false;

const clouds = [
  { x: 0.12, y: 0.34, speed: 0.0028, w: 0.13, h: 0.072 },
  { x: 0.39, y: 0.39, speed: 0.0036, w: 0.15, h: 0.084 },
  { x: 0.65, y: 0.31, speed: 0.0023, w: 0.12, h: 0.068 },
  { x: 0.86, y: 0.45, speed: 0.0045, w: 0.14, h: 0.078 },
  { x: 0.5, y: 0.49, speed: 0.0031, w: 0.11, h: 0.064 },
];

function announce(msg) {
  if (!announcerEl) return;
  announcerEl.textContent = '';
  requestAnimationFrame(() => {
    announcerEl.textContent = msg;
  });
}

function loadPrefs() {
  try {
    const raw = localStorage.getItem(PREFS_KEY);
    if (!raw) return;
    const p = JSON.parse(raw);
    if (p.mode && Object.values(VictoryMode).includes(p.mode)) model.victoryMode = p.mode;
    if (p.twist && Object.values(ArenaTwist).includes(p.twist)) model.arenaTwist = p.twist;
    if (p.map && Object.values(ArenaMap).includes(p.map)) arenaMap = p.map;
    if (p.sky) skyTheme = findSkyTheme(p.sky);
    if (typeof p.balloons === 'boolean') model.balloonsEnabled = p.balloons;
    if (typeof p.teams === 'boolean') model.teamPlay = p.teams;
    if (typeof p.muted === 'boolean') sound.setMuted(p.muted);
    if (Array.isArray(p.seats) && p.seats.length === 4) {
      seatKinds = p.seats.map((s, i) => {
        const def = i === 0 ? SeatKind.KEYS : i === 1 ? SeatKind.BOT_NORMAL : SeatKind.OUT;
        if (!Object.values(SeatKind).includes(s) || s === SeatKind.GAMEPAD) return def;
        return s;
      });
    }
  } catch {
    // Ignore storage access errors in private/restricted iframes.
  }
}

function savePrefs() {
  try {
    localStorage.setItem(
      PREFS_KEY,
      JSON.stringify({
        mode: model.victoryMode,
        twist: model.arenaTwist,
        map: arenaMap,
        sky: skyTheme.id,
        balloons: model.balloonsEnabled,
        teams: model.teamPlay,
        muted: sound.isMuted(),
        seats: seatKinds.map((k, i) =>
          k === SeatKind.GAMEPAD ? (i === 0 ? SeatKind.KEYS : SeatKind.OUT) : k
        ),
      })
    );
  } catch {
    // Ignore storage access errors.
  }
}

function syncToolbar() {
  const muted = sound.isMuted();
  btnMute.setAttribute('aria-pressed', muted ? 'true' : 'false');
  btnMute.setAttribute('aria-label', muted ? 'Unmute audio' : 'Mute audio');
  const label = btnMute.querySelector('.btn-label');
  if (label) label.textContent = muted ? 'Muted' : 'Sound';

  toolbarEl.classList.toggle('playing', screen === 'PLAYING' && !paused);
  btnPause.disabled = screen !== 'PLAYING' || model.phase !== MatchPhase.RUNNING;
}

function syncSeatActive() {
  for (let i = 0; i < 4; i++) {
    model.seatActive[i] = isSeatActive(seatKinds[i]);
  }
}

function canStart() {
  let active = 0;
  let t0 = false;
  let t1 = false;
  for (let i = 0; i < 4; i++) {
    if (isSeatActive(seatKinds[i])) {
      active++;
      if (teamID(i) === 0) t0 = true;
      else t1 = true;
    }
  }
  return model.teamPlay ? t0 && t1 : active >= 2;
}

function seatForPadIndex(padIdx) {
  for (let i = 0; i < 4; i++) {
    if (seatKinds[i] === SeatKind.GAMEPAD && seatPadIndex[i] === padIdx) return i;
  }
  return -1;
}

function refreshConnectedPads() {
  const list = typeof navigator.getGamepads === 'function' ? navigator.getGamepads() : [];
  connectedPadIndices.length = 0;
  for (let i = 0; i < list.length; i++) {
    const gp = list[i];
    if (gp && gp.connected) connectedPadIndices.push(gp.index);
  }
  for (let i = 0; i < 4; i++) {
    if (seatKinds[i] === SeatKind.GAMEPAD && !connectedPadIndices.includes(seatPadIndex[i])) {
      seatPadIndex[i] = -1;
      seatKinds[i] = i === 0 ? SeatKind.KEYS : SeatKind.OUT;
    }
  }
  syncSeatActive();
}

function joinGamepad(padIdx) {
  sound.unlock();
  if (screen === 'TITLE') {
    screen = 'LOBBY';
    sound.play('CUE', 0);
    announce('Pilot assignment lobby');
    syncToolbar();
  }
  if (screen !== 'LOBBY') return;
  if (seatForPadIndex(padIdx) >= 0) return;

  let target = -1;
  for (let i = 0; i < 4; i++) {
    if (seatKinds[i] === SeatKind.OUT) {
      target = i;
      break;
    }
  }
  if (target < 0) {
    for (let i = 0; i < 4; i++) {
      if (isSeatBot(seatKinds[i])) {
        target = i;
        break;
      }
    }
  }
  if (target < 0) target = 0;

  seatKinds[target] = SeatKind.GAMEPAD;
  seatPadIndex[target] = padIdx;
  syncSeatActive();
  sound.play('LAUNCH', panForArenaX(target * 480 + 240));
  announce(`Gamepad ${padIdx + 1} joined Player ${target + 1}`);
}

function cycleSeat(id, dir = 1) {
  const opts = [];
  opts.push({ kind: SeatKind.KEYS, pad: -1 });
  for (const padIdx of connectedPadIndices) {
    const takenByOther = seatKinds.some(
      (k, j) => j !== id && k === SeatKind.GAMEPAD && seatPadIndex[j] === padIdx
    );
    if (!takenByOther) opts.push({ kind: SeatKind.GAMEPAD, pad: padIdx });
  }
  opts.push({ kind: SeatKind.BOT_EASY, pad: -1 });
  opts.push({ kind: SeatKind.BOT_NORMAL, pad: -1 });
  opts.push({ kind: SeatKind.BOT_ACE, pad: -1 });
  opts.push({ kind: SeatKind.OUT, pad: -1 });

  const curKind = seatKinds[id];
  const curPad = curKind === SeatKind.GAMEPAD ? seatPadIndex[id] : -1;
  const curIdx = opts.findIndex((o) => o.kind === curKind && o.pad === curPad);
  const nextIdx = curIdx < 0 ? 0 : (curIdx + (dir >= 0 ? 1 : -1) + opts.length) % opts.length;
  seatKinds[id] = opts[nextIdx].kind;
  seatPadIndex[id] = opts[nextIdx].pad;
  syncSeatActive();
  savePrefs();
}

function startMatch() {
  if (!canStart()) return;
  sound.unlock();
  syncSeatActive();
  effects.reset();
  const seed = (Date.now() ^ Math.floor(Math.random() * 0xffffffff)) >>> 0;
  botPilot.reset(seed);
  simTick = 0;
  simAcc = 0;
  paused = false;
  model.startMatch(arenaMap, seed);
  prevPlanes = model.snapshotPlanes();
  screen = 'PLAYING';
  sound.play('CUE', 0);
  syncToolbar();
  announce(`Match started on ${ARENA_MAP_LABELS[arenaMap]}`);
}

function returnToLobby() {
  sound.silenceEngines();
  effects.reset();
  paused = false;
  simAcc = 0;
  model.resetMatch(arenaMap);
  prevPlanes = null;
  screen = 'LOBBY';
  syncToolbar();
  announce('Returned to pilot assignment lobby');
}

function togglePause() {
  if (screen !== 'PLAYING' || model.phase !== MatchPhase.RUNNING) return;
  paused = !paused;
  if (paused) sound.silenceEngines();
  syncToolbar();
  announce(paused ? 'Paused' : 'Resumed');
}

function activateLobbyFocus(focusIndex, dir = 1) {
  sound.unlock();
  if (focusIndex >= 0 && focusIndex < 4) {
    cycleSeat(focusIndex, dir);
  } else if (focusIndex === 4) {
    model.victoryMode = nextVictoryMode(model.victoryMode);
    savePrefs();
  } else if (focusIndex === 5) {
    arenaMap = nextArenaMap(arenaMap);
    savePrefs();
  } else if (focusIndex === 6) {
    model.balloonsEnabled = !model.balloonsEnabled;
    savePrefs();
  } else if (focusIndex === 7) {
    model.arenaTwist = nextArenaTwist(model.arenaTwist);
    savePrefs();
  } else if (focusIndex === 8) {
    model.teamPlay = !model.teamPlay;
    savePrefs();
  } else if (focusIndex === 9) {
    skyTheme = nextSkyTheme(skyTheme);
    savePrefs();
  } else if (focusIndex === 10) {
    sound.setMuted(!sound.isMuted());
    savePrefs();
    syncToolbar();
  } else if (focusIndex === 11) {
    startMatch();
  }
}

function currentWindNorm() {
  if (model.arenaTwist !== ArenaTwist.DYNAMIC_WIND) return -0.25;
  return Math.max(-1.0, Math.min(1.0, model.currentWindFixedPerTick / 110.0));
}

function windReadout() {
  if (model.arenaTwist !== ArenaTwist.DYNAMIC_WIND) return null;
  const w = currentWindNorm();
  const aw = Math.abs(w);
  if (aw < 0.14) return 'CALM';
  const n = aw > 0.68 ? 3 : aw > 0.36 ? 2 : 1;
  const g = w < 0 ? '◀' : '▶';
  return `WIND ${g.repeat(n)}`;
}

function isInsideCloud(x, y) {
  const nx = x / 1920.0;
  const ny = 0.88 - ((y - 90.0) / 900.0) * 0.81;
  for (const cl of clouds) {
    if (Math.abs(nx - cl.x) <= cl.w * 0.62 && Math.abs(ny - cl.y) <= cl.h * 0.6) return true;
  }
  return false;
}

function pollGamepads() {
  const pads = typeof navigator.getGamepads === 'function' ? navigator.getGamepads() : [];
  refreshConnectedPads();

  if (controlsDialog.open) return;

  const now = performance.now();
  for (const gp of pads) {
    if (!gp || !gp.connected) continue;
    const prev = prevPadButtons.get(gp.index) || [];
    const btnA = Boolean(gp.buttons[0]?.pressed);
    const btnB = Boolean(gp.buttons[1]?.pressed);
    const btnStart = Boolean(gp.buttons[9]?.pressed);
    const btnUp = Boolean(gp.buttons[12]?.pressed);
    const btnDown = Boolean(gp.buttons[13]?.pressed);
    const btnLeft = Boolean(gp.buttons[14]?.pressed);
    const btnRight = Boolean(gp.buttons[15]?.pressed);

    const aEdge = btnA && !prev[0];
    const bEdge = btnB && !prev[1];
    const startEdge = btnStart && !prev[9];

    if (startEdge) {
      sound.unlock();
      if (screen === 'TITLE') {
        screen = 'LOBBY';
        sound.play('CUE', 0);
        syncToolbar();
      } else if (screen === 'LOBBY') {
        startMatch();
      } else if (model.phase === MatchPhase.FINISHED) {
        returnToLobby();
      } else {
        togglePause();
      }
    }

    if (screen === 'TITLE' && (aEdge || bEdge)) {
      joinGamepad(gp.index);
    } else if (screen === 'LOBBY') {
      if (aEdge) {
        if (seatForPadIndex(gp.index) < 0) joinGamepad(gp.index);
        else activateLobbyFocus(lobbyFocus, 1);
      } else if (bEdge) {
        screen = 'TITLE';
        syncToolbar();
      }
      const ax = Math.abs(gp.axes[0] || 0) > 0.55 ? gp.axes[0] : btnRight ? 1 : btnLeft ? -1 : 0;
      const ay = Math.abs(gp.axes[1] || 0) > 0.55 ? gp.axes[1] : btnDown ? 1 : btnUp ? -1 : 0;
      const nx = ax > 0.55 ? 1 : ax < -0.55 ? -1 : 0;
      const ny = ay > 0.55 ? 1 : ay < -0.55 ? -1 : 0;

      if (ny !== 0 && (ny !== lastPadNavY || now - lastPadNavMs >= 190)) {
        lobbyFocus = (lobbyFocus + ny + 12) % 12;
        lastPadNavY = ny;
        lastPadNavMs = now;
      } else if (ny === 0) {
        lastPadNavY = 0;
      }
      if (ny === 0 && nx !== 0 && (nx !== lastPadNavX || now - lastPadNavMs >= 190)) {
        activateLobbyFocus(lobbyFocus, nx);
        lastPadNavX = nx;
        lastPadNavMs = now;
      } else if (nx === 0) {
        lastPadNavX = 0;
      }
    } else if (screen === 'PLAYING' && model.phase === MatchPhase.FINISHED && aEdge) {
      returnToLobby();
    }

    prevPadButtons.set(
      gp.index,
      gp.buttons.map((b) => Boolean(b.pressed))
    );
  }
}

function readSeatInput(seatIdx) {
  const kind = seatKinds[seatIdx];
  if (kind === SeatKind.KEYS) {
    const layout = KEY_LAYOUTS[seatIdx];
    const left = pressedKeys.has(layout.left);
    const right = pressedKeys.has(layout.right);
    const fire = pressedKeys.has(layout.action);
    const turn = (right ? 1 : 0) - (left ? 1 : 0);
    return { turn, fire };
  }
  if (kind === SeatKind.GAMEPAD) {
    const padIdx = seatPadIndex[seatIdx];
    const pads = typeof navigator.getGamepads === 'function' ? navigator.getGamepads() : [];
    const gp = pads[padIdx];
    if (!gp || !gp.connected) return INPUT_NONE;
    const stickX = gp.axes[0] || 0;
    const dLeft = gp.buttons[14]?.pressed ? -1 : 0;
    const dRight = gp.buttons[15]?.pressed ? 1 : 0;
    const turn = Math.abs(stickX) > 0.22 ? stickX : dLeft + dRight;
    const fire = Boolean(
      gp.buttons[0]?.pressed ||
        gp.buttons[1]?.pressed ||
        gp.buttons[2]?.pressed ||
        gp.buttons[5]?.pressed ||
        gp.buttons[7]?.pressed ||
        (gp.buttons[7]?.value || 0) > 0.35
    );
    return { turn, fire };
  }
  if (isSeatBot(kind)) {
    return botPilot.decide(seatIdx, model, difficultyForSeat(kind), simTick);
  }
  return INPUT_NONE;
}

function stepSimulation() {
  simTick++;
  const inputs = [readSeatInput(0), readSeatInput(1), readSeatInput(2), readSeatInput(3)];
  const before = model.snapshotPlanes();
  prevPlanes = before;
  const res = model.step(inputs, FIXED_STEP);

  for (let i = 0; i < Math.min(2, res.newBullets.length); i++) {
    const b = res.newBullets[i];
    effects.emitMuzzleFlash(b.x, b.y, b.vx, b.vy);
    sound.play('SHOT', panForArenaX(b.x));
  }
  if (res.hits.length > 0) {
    const allMutual = res.hits.every(
      (h) => model.planes[h.shooterID].score <= before[h.shooterID].score
    );
    const pan = panForArenaX(model.planes[res.hits[0].targetID].x);
    sound.play(allMutual ? 'MID_AIR_CRUNCH' : 'CRASH', pan);
  }

  for (const p of model.planes) {
    const prev = before[p.playerID];
    const pan = panForArenaX(p.x);
    if (prev.orig.mode === Mode.PRELAUNCH && p.orig.mode === Mode.RUNWAY) {
      sound.play('LAUNCH', pan);
    }
    if (prev.phase !== PlanePhase.RECOVERY && p.phase === PlanePhase.RECOVERY) {
      model.stats.get(p.playerID).stalls++;
      effects.emitStallPuff(p.x, p.y, p.vx);
      sound.play('RECOVERY', pan);
    }
    if (prev.phase === PlanePhase.RECOVERY && p.phase === PlanePhase.FLYING) {
      sound.play('ENGINE_RESTART', pan);
    }
    if (prev.phase !== PlanePhase.DEAD && p.phase === PlanePhase.DEAD) {
      if (res.hits.length === 0) {
        model.stats.get(p.playerID).environmentCrashes++;
        const hitObs = model.origModel.overlapsObstacle(prev.orig);
        sound.play(hitObs ? 'HANGAR_CLANG' : 'CRASH', pan);
      }
      effects.emitExplosion(p.x, p.y, PLAYER_PRIMARY[p.playerID], res.hits.length >= 2);
    }
    if (
      model.victoryMode === VictoryMode.LIVES_ELIMINATION &&
      model.arenaTwist !== ArenaTwist.SUDDEN_DEATH &&
      prev.livesRemaining > 1 &&
      p.livesRemaining === 1
    ) {
      sound.play('LAST_LIFE', pan);
    }
    effects.emitFlightTrails(p);

    const wasCloud = effects.cloudOccupancy[p.playerID];
    const inCloud =
      p.isAlive &&
      (p.phase === PlanePhase.FLYING || p.phase === PlanePhase.RECOVERY) &&
      isInsideCloud(p.x, p.y);
    effects.cloudOccupancy[p.playerID] = inCloud;
    if (wasCloud && !inCloud && p.isAlive) {
      effects.emitCloudWake(p.x, p.y, p.vx, p.vy);
    }
  }

  for (const pop of res.balloonPops) {
    effects.emitExplosion(pop.x, pop.y, pop.isZeppelin ? '#d9e0f0' : '#eb472e', pop.isZeppelin);
    sound.play(pop.isZeppelin ? 'MID_AIR_CRUNCH' : 'CRASH', panForArenaX(pop.x));
    if (pop.shooterID !== null && pop.points > 0) {
      effects.emitCallout(
        pop.x,
        pop.y,
        pop.isZeppelin ? `+${pop.points} ZEP` : `+${pop.points}`,
        pop.isZeppelin ? '#ffe04c' : '#ffffff'
      );
    }
  }
  for (const hp of res.balloonArmorHits) {
    effects.emitMuzzleFlash(hp[0], hp[1], 0, 80);
    sound.play('HANGAR_CLANG', panForArenaX(hp[0]));
  }
  for (const pid of res.extraLivesAwarded) {
    const p = model.planes[pid];
    effects.emitCallout(p.x, p.y, '+1 LIFE!', '#75ff59');
    sound.play('ENGINE_RESTART', panForArenaX(p.x));
  }

  if (res.finished) {
    if (model.winnerTeamID !== null) {
      for (let i = 0; i < 4; i++) {
        if (model.seatActive[i] && teamID(i) === model.winnerTeamID) sessionWins[i]++;
      }
      announce(`Game over. Team ${teamLabel(model.winnerTeamID)} wins.`);
    } else if (model.winnerPlayerID !== null) {
      sessionWins[model.winnerPlayerID]++;
      announce(`Game over. Player ${model.winnerPlayerID + 1} wins.`);
    } else {
      announce("Game over. It's a draw.");
    }
    sound.silenceEngines();
    if (model.winnerPlayerID !== null || model.winnerTeamID !== null) {
      sound.play('CUE', 0);
    }
    syncToolbar();
  }
}

function stepFrame(dt) {
  pollGamepads();
  if (paused || demoFrozen) {
    sound.silenceEngines();
    return;
  }

  const windNorm = currentWindNorm();
  const baseDir = model.arenaTwist === ArenaTwist.DYNAMIC_WIND ? windNorm * 3.8 : -1.0;
  for (const cl of clouds) {
    cl.x += cl.speed * skyTheme.cloudSpeedMult * baseDir * dt;
    if (cl.x < -0.15) cl.x += 1.3;
    if (cl.x > 1.15) cl.x -= 1.3;
  }
  pulsePhase += dt;
  effects.step(dt, skyTheme, windNorm, reducedMotion);

  if (screen === 'PLAYING' && model.phase === MatchPhase.RUNNING && !demoFrozen) {
    simAcc += dt;
    let steps = 0;
    while (simAcc >= FIXED_STEP && steps < 6) {
      stepSimulation();
      simAcc -= FIXED_STEP;
      steps++;
    }
    if (steps === 6) simAcc = 0;
  } else {
    simAcc = 0;
  }

  sound.updateEngines(model, screen === 'PLAYING' && model.phase === MatchPhase.RUNNING && !paused);
}

function drawFrame() {
  const w = LOGICAL_W;
  const h = LOGICAL_H;
  const footerH = 66;
  const arenaH = h - footerH;
  const groundY = arenaH - 5;

  if (screen === 'TITLE') {
    drawTitleScreen(w, h);
    return;
  }

  const windNorm = currentWindNorm();
  ctx.save();
  ctx.translate(effects.shakeX, effects.shakeY);

  renderer.drawSky(ctx, w, arenaH, groundY, skyTheme);
  if (effects.lightningAlpha > 0.01) {
    ctx.fillStyle = `rgba(255, 255, 255, ${(effects.lightningAlpha * 0.45).toFixed(3)})`;
    ctx.fillRect(0, 0, w, arenaH);
  }
  renderer.drawTerrain(ctx, w, arenaH, groundY, skyTheme, arenaMap, pulsePhase, windNorm, effects.windsockPhase);
  renderer.drawObstacles(ctx, w, arenaH, groundY, skyTheme, arenaMap, windNorm, effects.windsockPhase);

  const xScale = w / 1920.0;
  const spriteW = Math.max(52, w * (19 / 336));
  const spriteH = spriteW * (54 / 68);
  const runwayCenterY = groundY - Math.max(13, spriteH * 0.28);
  const ceilingY = arenaH * (16 / 238);
  const altScale = (runwayCenterY - ceilingY) / 900.0;
  const alpha =
    model.phase === MatchPhase.RUNNING ? Math.max(0, Math.min(1, simAcc / FIXED_STEP)) : 1;

  effects.draw(ctx, xScale, runwayCenterY, altScale, 90.0);

  // Balloons & Zeppelins (interpolated)
  const bScale = Math.max(0.85, w / 1200);
  for (const b of model.balloons) {
    if (!b.isAlive) continue;
    let bx = b.x - b.vx * ((1 - alpha) * FIXED_STEP);
    if (bx < 0) bx += 1920;
    if (bx > 1920) bx -= 1920;
    renderer.drawBalloon(ctx, b, bx * xScale, runwayCenterY - (b.y - 90) * altScale, bScale, pulsePhase);
  }

  // Planes (interpolated)
  const pScale = Math.max(0.85, spriteW / 64);
  for (const p of model.planes) {
    let rx = p.x;
    let ry = p.y;
    let ra = p.angle;
    if (p.isAlive && prevPlanes && prevPlanes[p.playerID]?.isAlive) {
      const prev = prevPlanes[p.playerID];
      if (
        prev.phase === p.phase ||
        (prev.phase !== PlanePhase.RUNWAY && p.phase !== PlanePhase.RUNWAY)
      ) {
        let dx = p.x - prev.x;
        if (dx > 960) dx -= 1920;
        if (dx < -960) dx += 1920;
        rx = prev.x + dx * alpha;
        if (rx < 0) rx += 1920;
        if (rx > 1920) rx -= 1920;
        ry = prev.y + (p.y - prev.y) * alpha;
        let da = p.angle - prev.angle;
        while (da <= -Math.PI) da += Math.PI * 2;
        while (da > Math.PI) da -= Math.PI * 2;
        if (Math.abs(da) <= 0.65) ra = prev.angle + da * alpha;
      }
    }
    const sx = rx * xScale;
    const sy = runwayCenterY - (ry - 90) * altScale;
    if (p.isAlive) {
      const eng = p.orig.mode === Mode.RUNWAY || p.orig.mode === Mode.FLIGHT;
      renderer.drawPlane(ctx, sx, sy, ra, p.playerID, pScale, eng, model.teamPlay, pulsePhase);
    } else if (p.orig.mode === Mode.EXPLODING) {
      renderer.drawExplosion(ctx, sx, sy, p.orig.counter, p.orig.heading, PLAYER_PRIMARY[p.playerID]);
    }
  }

  // Bullets (interpolated)
  for (const b of model.bullets) {
    let bx = b.x;
    let by = b.y;
    if (b.age >= FIXED_STEP) {
      const back = (1 - alpha) * FIXED_STEP;
      bx -= b.vx * back;
      by -= b.vy * back;
    }
    const sx = bx * xScale;
    const sy = runwayCenterY - (by - 90) * altScale;
    const tLen = skyTheme.brightTracers ? 22 : 14;
    const sgnX = b.vx >= 0 ? 1 : -1;
    const sgnY = b.vy >= 0 ? 1 : -1;
    ctx.strokeStyle = skyTheme.brightTracers ? '#fff5a6' : 'rgba(255,255,255,0.85)';
    ctx.lineWidth = skyTheme.brightTracers ? 3 : 2;
    ctx.beginPath();
    ctx.moveTo(sx - sgnX * tLen, sy + sgnY * 4);
    ctx.lineTo(sx, sy);
    ctx.stroke();
    ctx.fillStyle = '#ffe66b';
    ctx.beginPath();
    ctx.arc(sx, sy, 2.8, 0, Math.PI * 2);
    ctx.fill();
  }

  // Dynamic Wind streaks
  if (model.arenaTwist === ArenaTwist.DYNAMIC_WIND) {
    const aw = Math.abs(windNorm);
    if (aw > 0.14) {
      const sLen = 14 + aw * 28;
      const dir = windNorm < 0 ? -1 : 1;
      ctx.strokeStyle = `rgba(255, 255, 255, ${(0.08 + aw * 0.22).toFixed(3)})`;
      ctx.lineWidth = 1.6;
      for (let i = 0; i < 12; i++) {
        const spd = (0.14 + aw * 0.42) * (0.8 + (i % 4) * 0.12);
        let rawX = (i * 0.17 + pulsePhase * (windNorm < 0 ? -spd : spd)) % 1.0;
        if (rawX < 0) rawX += 1.0;
        const sx = w * rawX;
        const sy = arenaH * (0.1 + ((i * 19) % 66) / 100);
        ctx.beginPath();
        ctx.moveTo(sx - dir * sLen, sy);
        ctx.lineTo(sx, sy);
        ctx.stroke();
      }
    }
  }

  // Occluding clouds
  for (const cl of clouds) {
    renderer.drawCloud(ctx, w * cl.x, arenaH * cl.y, w * cl.w, arenaH * cl.h, skyTheme.cloudColor);
  }

  // Storm lightning silhouettes inside clouds
  if (effects.lightningAlpha > 0.28) {
    ctx.fillStyle = `rgba(0, 0, 0, ${(effects.lightningAlpha * 0.72).toFixed(3)})`;
    for (const p of model.planes) {
      if (p.isAlive && effects.cloudOccupancy[p.playerID]) {
        const sx = p.x * xScale;
        const sy = runwayCenterY - (p.y - 90) * altScale;
        ctx.beginPath();
        ctx.ellipse(sx, sy, spriteW * 0.34, spriteH * 0.16, 0, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }
  ctx.restore();

  // Footer score/lives bar
  ctx.fillStyle =
    arenaMap === ArenaMap.CARRIER
      ? '#3d454f'
      : arenaMap === ArenaMap.CANYON
        ? '#ad703d'
        : skyTheme.groundColor;
  ctx.fillRect(0, arenaH, w, footerH);
  drawFooterCounters(w, arenaH, footerH);

  if (screen === 'PLAYING') drawStatusPill(w);

  if (screen === 'LOBBY') {
    drawLobbyOverlay(w, h);
  } else if (paused) {
    drawPauseOverlay(w, h);
  } else if (model.phase === MatchPhase.FINISHED) {
    drawGameOverOverlay(w, h);
  }
}

function drawTitleScreen(w, h) {
  const groundY = h * (226 / 256);
  renderer.drawSky(ctx, w, h, groundY, skyTheme);
  renderer.drawTerrain(ctx, w, h, groundY, skyTheme, arenaMap, pulsePhase, -0.25, effects.windsockPhase);
  renderer.drawObstacles(ctx, w, h, groundY, skyTheme, arenaMap, -0.25, effects.windsockPhase);

  // Decorative patrolling biplanes on title
  renderer.drawPlane(
    ctx,
    w * (((pulsePhase * 0.055) % 1.2) - 0.1),
    h * 0.22 + Math.sin(pulsePhase * 1.4) * 14,
    0.04,
    0,
    1.15,
    true,
    false,
    pulsePhase
  );
  renderer.drawPlane(
    ctx,
    w * (1.1 - ((pulsePhase * 0.048 + 0.35) % 1.2)),
    h * 0.68 + Math.cos(pulsePhase * 1.6) * 10,
    Math.PI - 0.06,
    1,
    1.1,
    true,
    false,
    pulsePhase
  );

  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = '#3dff0d';
  ctx.font = 'bold 76px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('DOGFIGHT ARENA', w * 0.5, h * 0.33);
  ctx.font = 'bold 34px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('CLASSIC BIPLANE COMBAT', w * 0.5, h * 0.42);

  ctx.fillStyle = '#ffff00';
  ctx.font = 'bold 21px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('INSPIRED BY DOGFIGHT SIMULATOR V1.2B', w * 0.5, h * 0.53);
  ctx.fillStyle = '#ff8f0a';
  ctx.font = 'bold 26px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('ORIGINAL GAME BY DAN RHODES - 1994', w * 0.5, h * 0.59);
  ctx.fillStyle = '#ffffff';
  ctx.font = 'bold 18px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('WEB EDITION · 1–4 PLAYERS · KEYBOARD & GAMEPADS', w * 0.5, h * 0.64);

  if (Math.sin(pulsePhase * 4.5) > -0.3) {
    ctx.fillStyle = '#ffff00';
    ctx.font = 'bold 30px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillText('CLICK, PRESS SPACE, OR CONTROLLER A', w * 0.5, h * 0.77);
  }
}

function drawStatusPill(w) {
  const parts = [];
  const wind = windReadout();
  if (wind) parts.push(wind);
  if (paused) parts.push('PAUSED');
  else if (model.victoryMode === VictoryMode.TIME_LIMIT) {
    const secs = Math.ceil(model.timeRemaining);
    const mm = String(Math.floor(secs / 60)).padStart(2, '0');
    const ss = String(secs % 60).padStart(2, '0');
    parts.push(`${mm}:${ss}`);
  }
  if (sound.isMuted()) parts.push('MUTED');
  if (!parts.length) return;

  const text = parts.join('  ·  ');
  ctx.font = 'bold 15px ui-monospace, SFMono-Regular, Menlo, monospace';
  const tw = ctx.measureText(text).width;
  const rx = w - 16 - tw - 22;
  roundRect(ctx, rx, 12, tw + 22, 28, 7);
  ctx.fillStyle = 'rgba(0,0,0,0.6)';
  ctx.fill();
  ctx.fillStyle = '#ffffff';
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillText(text, rx + (tw + 22) * 0.5, 26.5);
}

function drawFooterCounters(w, arenaH, footerH) {
  const fracs = [0.095, 0.381, 0.619, 0.905];
  const pulse = (Math.sin(pulsePhase * 8.0) + 1.0) * 0.5 > 0.5;
  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';

  for (let i = 0; i < 4; i++) {
    const p = model.planes[i];
    const active = isSeatActive(seatKinds[i]);
    const val =
      model.victoryMode === VictoryMode.LIVES_ELIMINATION ? p.livesRemaining : p.score;
    const cx = w * fracs[i];
    const cy = arenaH + footerH * 0.44;
    const lastLife =
      active &&
      model.victoryMode === VictoryMode.LIVES_ELIMINATION &&
      model.arenaTwist !== ArenaTwist.SUDDEN_DEATH &&
      val === 1;

    ctx.font = 'bold 38px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillStyle = lastLife
      ? pulse
        ? '#ff381f'
        : '#ffff00'
      : active
        ? '#ffffff'
        : 'rgba(255,255,255,0.28)';
    ctx.fillText(String(val), cx, cy);

    const pcol = PLAYER_PRIMARY[i];
    ctx.globalAlpha = active ? 1 : 0.25;
    ctx.fillStyle = pcol;
    ctx.fillRect(cx - 28, arenaH + footerH - 18, 56, 4);
    ctx.globalAlpha = 1;

    if (active && model.balloonsEnabled) {
      for (let k = 0; k < 5; k++) {
        ctx.fillStyle = k < p.balloonPoints ? '#ffff00' : 'rgba(0,0,0,0.34)';
        ctx.beginPath();
        ctx.arc(cx - 14 + k * 7, arenaH + footerH - 8, 2.6, 0, Math.PI * 2);
        ctx.fill();
      }
    } else if (active && (isSeatBot(seatKinds[i]) || model.teamPlay)) {
      let tag = model.teamPlay ? `T${teamID(i) + 1}` : '';
      if (isSeatBot(seatKinds[i])) {
        const dt = difficultyForSeat(seatKinds[i]).shortTag;
        tag = tag ? `${tag}·${dt}` : dt;
      }
      ctx.font = 'bold 11px ui-monospace, SFMono-Regular, Menlo, monospace';
      ctx.fillStyle = 'rgba(255,255,255,0.88)';
      ctx.fillText(tag, cx, arenaH + footerH - 7);
    }
  }
}

function drawLobbyOverlay(w, h) {
  lobbyHitRects.length = 0;
  const pw = 740;
  const ph = 560;
  const left = (w - pw) * 0.5;
  const top = (h - ph) * 0.5 - 10;

  roundRect(ctx, left, top, pw, ph, 14);
  ctx.fillStyle = 'rgba(5, 7, 14, 0.88)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.75)';
  ctx.lineWidth = 2.5;
  ctx.stroke();

  ctx.textBaseline = 'middle';
  ctx.textAlign = 'left';
  ctx.fillStyle = '#ffff00';
  ctx.font = 'bold 28px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('PILOT ASSIGNMENT', left + 30, top + 40);

  ctx.textAlign = 'right';
  const hint = connectedPadIndices.length
    ? `${connectedPadIndices.length} GAMEPAD${connectedPadIndices.length === 1 ? '' : 'S'} · PRESS A`
    : 'CLICK ROWS OR 1–4 · SPACE TO START';
  ctx.fillStyle = connectedPadIndices.length ? '#73ff73' : 'rgba(255,255,255,0.72)';
  ctx.font = 'bold 14px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText(hint, left + pw - 30, top + 40);

  let rowY = top + 82;
  const rowH = 36;
  for (let i = 0; i < 4; i++) {
    const ry = rowY - rowH * 0.5;
    lobbyHitRects.push({ focus: i, x: left + 18, y: ry, w: pw - 36, h: rowH - 2 });
    if (lobbyFocus === i || hoverRow === i) {
      roundRect(ctx, left + 18, ry, pw - 36, rowH - 2, 6);
      ctx.fillStyle = lobbyFocus === i ? 'rgba(255,255,0,0.22)' : 'rgba(255,255,255,0.1)';
      ctx.fill();
    }

    ctx.fillStyle = PLAYER_PRIMARY[i];
    ctx.beginPath();
    ctx.arc(left + 44, rowY - 1, 8, 0, Math.PI * 2);
    ctx.fill();

    ctx.textAlign = 'left';
    ctx.font = 'bold 19px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillText(`P${i + 1}`, left + 62, rowY);

    if (model.teamPlay) {
      const tid = teamID(i);
      ctx.fillStyle = tid === 0 ? '#8ff5ff' : '#ff6b47';
      roundRect(ctx, left + 100, rowY - 11, 36, 20, 4);
      ctx.fill();
      ctx.fillStyle = '#000000';
      ctx.textAlign = 'center';
      ctx.font = 'bold 13px ui-monospace, SFMono-Regular, Menlo, monospace';
      ctx.fillText(`T${tid + 1}`, left + 118, rowY - 0.5);
    }

    ctx.textAlign = 'left';
    ctx.font = 'bold 19px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillStyle = isSeatActive(seatKinds[i]) ? '#ffffff' : 'rgba(255,255,255,0.45)';
    ctx.fillText(
      seatLabel(i, seatKinds[i], seatPadIndex[i]),
      left + (model.teamPlay ? 150 : 104),
      rowY
    );

    if (sessionWins[i] > 0) {
      ctx.textAlign = 'right';
      ctx.fillStyle = '#ffff00';
      ctx.fillText(`W:${sessionWins[i]}`, left + pw - 34, rowY);
    }
    rowY += rowH;
  }

  rowY += 10;
  const opts = [
    [
      'MODE (M)',
      model.victoryMode === VictoryMode.LIVES_ELIMINATION &&
      model.arenaTwist === ArenaTwist.SUDDEN_DEATH
        ? '1 LIFE (SUDDEN)'
        : VICTORY_MODE_LABELS[model.victoryMode],
    ],
    ['MAP (B)', ARENA_MAP_LABELS[arenaMap]],
    ['BALLOONS (G)', model.balloonsEnabled ? 'ON (+1 LIFE / 5 PTS)' : 'OFF'],
    ['RULES (N)', ARENA_TWIST_LABELS[model.arenaTwist]],
    ['TEAMS (T)', model.teamPlay ? '2V2 (BLU+GRN vs ORG+PRP)' : 'FREE FOR ALL'],
    ['SKY (V)', skyTheme.label],
    ['AUDIO', sound.isMuted() ? 'MUTED' : 'ON'],
  ];

  for (let k = 0; k < opts.length; k++) {
    const fi = 4 + k;
    const ry = rowY - rowH * 0.5;
    lobbyHitRects.push({ focus: fi, x: left + 18, y: ry, w: pw - 36, h: rowH - 2 });
    if (lobbyFocus === fi || hoverRow === fi) {
      roundRect(ctx, left + 18, ry, pw - 36, rowH - 2, 6);
      ctx.fillStyle = lobbyFocus === fi ? 'rgba(255,255,0,0.22)' : 'rgba(255,255,255,0.1)';
      ctx.fill();
    }
    ctx.textAlign = 'left';
    ctx.font = 'bold 16px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillStyle = 'rgba(255,255,255,0.65)';
    ctx.fillText(opts[k][0], left + 34, rowY);
    ctx.font = 'bold 18px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillStyle = '#ffffff';
    ctx.fillText(opts[k][1], left + 195, rowY);
    rowY += rowH;
  }

  const ready = canStart();
  const btnX = left + 28;
  const btnY = top + ph - 62;
  const btnW = pw - 56;
  const btnH = 44;
  lobbyHitRects.push({ focus: 11, x: btnX, y: btnY, w: btnW, h: btnH });

  roundRect(ctx, btnX, btnY, btnW, btnH, 8);
  ctx.fillStyle = ready
    ? lobbyFocus === 11 || hoverRow === 11
      ? '#75ff4c'
      : '#4ec236'
    : 'rgba(255,255,255,0.15)';
  ctx.fill();
  if (lobbyFocus === 11) {
    ctx.strokeStyle = '#ffffff';
    ctx.lineWidth = 2.5;
    ctx.stroke();
  }
  ctx.textAlign = 'center';
  ctx.font = 'bold 22px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillStyle = ready ? '#000000' : 'rgba(255,255,255,0.5)';
  ctx.fillText(
    ready ? 'START MATCH (SPACE)' : model.teamPlay ? 'NEED BOTH TEAMS' : 'NEED 2+ PILOTS',
    btnX + btnW * 0.5,
    btnY + btnH * 0.5 + 1
  );
}

function drawPauseOverlay(w, h) {
  roundRect(ctx, w * 0.5 - 230, h * 0.5 - 70, 460, 140, 10);
  ctx.fillStyle = 'rgba(0,0,0,0.86)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.8)';
  ctx.lineWidth = 2.5;
  ctx.stroke();

  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = '#ffff00';
  ctx.font = 'bold 38px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText(';; PAUSED ;;', w * 0.5, h * 0.5 - 16);
  ctx.fillStyle = '#ffffff';
  ctx.font = 'bold 16px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('P TO RESUME   ·   ESC FOR LOBBY', w * 0.5, h * 0.5 + 30);
}

function drawGameOverOverlay(w, h) {
  const ph = 270 + model.awards.length * 28;
  const rx = w * 0.5 - 300;
  const ry = h * 0.5 - ph * 0.5;
  roundRect(ctx, rx, ry, 600, ph, 12);
  ctx.fillStyle = 'rgba(0,0,0,0.88)';
  ctx.fill();
  ctx.strokeStyle = 'rgba(255,255,255,0.85)';
  ctx.lineWidth = 2.5;
  ctx.stroke();

  ctx.textAlign = 'center';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = '#ffff00';
  ctx.font = 'bold 46px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('GAME OVER', w * 0.5, ry + 64);

  if (model.winnerTeamID !== null) {
    ctx.fillStyle = model.winnerTeamID === 0 ? '#8ff5ff' : '#ff8f24';
    ctx.font = 'bold 28px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillText(`TEAM ${teamLabel(model.winnerTeamID)} WINS`, w * 0.5, ry + 114);
  } else if (model.winnerPlayerID !== null) {
    ctx.fillStyle = PLAYER_PRIMARY[model.winnerPlayerID];
    ctx.font = 'bold 30px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillText(`PLAYER ${model.winnerPlayerID + 1} IS THE WINNER`, w * 0.5, ry + 114);
  } else {
    ctx.fillStyle = '#ffffff';
    ctx.font = 'bold 30px ui-monospace, SFMono-Regular, Menlo, monospace';
    ctx.fillText("IT'S A DRAW", w * 0.5, ry + 114);
  }

  let ay = ry + 164;
  ctx.font = 'bold 18px ui-monospace, SFMono-Regular, Menlo, monospace';
  for (const aw of model.awards) {
    ctx.fillStyle = '#ffff00';
    ctx.fillText(`${aw.title}  ·  P${aw.playerID + 1}  ·  ${aw.detail}`, w * 0.5, ay);
    ay += 28;
  }

  ctx.fillStyle = 'rgba(255,255,255,0.9)';
  ctx.font = 'bold 17px ui-monospace, SFMono-Regular, Menlo, monospace';
  ctx.fillText('CLICK, ENTER, OR SPACE FOR LOBBY', w * 0.5, ry + ph - 32);
}

function resizeCanvas() {
  const rect = canvas.getBoundingClientRect();
  const dpr = Math.min(2.5, window.devicePixelRatio || 1);
  const bw = Math.max(1, Math.round(rect.width * dpr));
  const bh = Math.max(1, Math.round(rect.height * dpr));
  if (canvas.width !== bw || canvas.height !== bh) {
    canvas.width = bw;
    canvas.height = bh;
  }
  ctx.setTransform(bw / LOGICAL_W, 0, 0, bh / LOGICAL_H, 0, 0);
}

function canvasPoint(ev) {
  const rect = canvas.getBoundingClientRect();
  return [
    ((ev.clientX - rect.left) / Math.max(1, rect.width)) * LOGICAL_W,
    ((ev.clientY - rect.top) / Math.max(1, rect.height)) * LOGICAL_H,
  ];
}

canvas.addEventListener('mousemove', (ev) => {
  if (screen !== 'LOBBY') {
    hoverRow = -1;
    return;
  }
  const [x, y] = canvasPoint(ev);
  const hit = lobbyHitRects.find((r) => x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h);
  hoverRow = hit ? hit.focus : -1;
});

canvas.addEventListener('pointerdown', (ev) => {
  sound.unlock();
  canvas.focus({ preventScroll: true });
  if (screen === 'TITLE') {
    screen = 'LOBBY';
    sound.play('CUE', 0);
    syncToolbar();
    announce('Pilot assignment lobby');
    return;
  }
  if (screen === 'LOBBY') {
    const [x, y] = canvasPoint(ev);
    const hit = lobbyHitRects.find((r) => x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h);
    if (hit) {
      lobbyFocus = hit.focus;
      activateLobbyFocus(hit.focus, ev.button === 2 ? -1 : 1);
    }
    return;
  }
  if (model.phase === MatchPhase.FINISHED) {
    returnToLobby();
  } else if (paused) {
    togglePause();
  }
});

canvas.addEventListener('contextmenu', (ev) => {
  if (screen === 'LOBBY') ev.preventDefault();
});

window.addEventListener('keydown', (ev) => {
  if (controlsDialog.open) return;

  if (SCROLL_BLOCK_CODES.has(ev.code)) ev.preventDefault();
  sound.unlock();

  if (ev.repeat) {
    pressedKeys.add(ev.code);
    return;
  }
  pressedKeys.add(ev.code);

  if (screen === 'TITLE') {
    if (ev.code === 'Space' || ev.code === 'Enter') {
      screen = 'LOBBY';
      sound.play('CUE', 0);
      syncToolbar();
      announce('Pilot assignment lobby');
    }
    return;
  }

  if (screen === 'LOBBY') {
    switch (ev.code) {
      case 'ArrowUp':
        lobbyFocus = (lobbyFocus + 11) % 12;
        break;
      case 'ArrowDown':
        lobbyFocus = (lobbyFocus + 1) % 12;
        break;
      case 'ArrowLeft':
        activateLobbyFocus(lobbyFocus, -1);
        break;
      case 'ArrowRight':
        activateLobbyFocus(lobbyFocus, 1);
        break;
      case 'Enter':
      case 'Space':
        if (lobbyFocus === 11 || ev.code === 'Space') startMatch();
        else activateLobbyFocus(lobbyFocus, 1);
        break;
      case 'Digit1': cycleSeat(0, 1); break;
      case 'Digit2': cycleSeat(1, 1); break;
      case 'Digit3': cycleSeat(2, 1); break;
      case 'Digit4': cycleSeat(3, 1); break;
      case 'KeyM': activateLobbyFocus(4); break;
      case 'KeyB': activateLobbyFocus(5); break;
      case 'KeyG': activateLobbyFocus(6); break;
      case 'KeyN': activateLobbyFocus(7); break;
      case 'KeyT': activateLobbyFocus(8); break;
      case 'KeyV': activateLobbyFocus(9); break;
      case 'Escape':
        screen = 'TITLE';
        syncToolbar();
        break;
      default:
        break;
    }
    return;
  }

  // Playing
  if (ev.code === 'KeyP') {
    togglePause();
  } else if (ev.code === 'Escape') {
    if (paused || model.phase === MatchPhase.FINISHED) returnToLobby();
    else togglePause();
  } else if (model.phase === MatchPhase.FINISHED && (ev.code === 'Enter' || ev.code === 'Space')) {
    returnToLobby();
  }
});

window.addEventListener('keyup', (ev) => {
  pressedKeys.delete(ev.code);
});

window.addEventListener('blur', () => {
  pressedKeys.clear();
});

window.addEventListener('gamepadconnected', () => refreshConnectedPads());
window.addEventListener('gamepaddisconnected', () => refreshConnectedPads());

// Toolbar buttons
btnMute.addEventListener('click', () => {
  sound.unlock();
  sound.setMuted(!sound.isMuted());
  savePrefs();
  syncToolbar();
  canvas.focus({ preventScroll: true });
});

btnPause.addEventListener('click', () => {
  sound.unlock();
  togglePause();
  canvas.focus({ preventScroll: true });
});

btnControls.addEventListener('click', () => {
  sound.unlock();
  if (screen === 'PLAYING' && model.phase === MatchPhase.RUNNING && !paused) {
    paused = true;
    sound.silenceEngines();
    syncToolbar();
  }
  if (typeof controlsDialog.showModal === 'function') controlsDialog.showModal();
});

// Fallback light-dismiss for browsers without dialog closedby="any"
controlsDialog.addEventListener('click', (ev) => {
  if (ev.target === controlsDialog) controlsDialog.close();
});

controlsDialog.addEventListener('close', () => {
  canvas.focus({ preventScroll: true });
});

if (document.fullscreenEnabled) {
  btnFullscreen.addEventListener('click', () => {
    sound.unlock();
    if (document.fullscreenElement) document.exitFullscreen?.().catch(() => {});
    else document.documentElement.requestFullscreen?.().catch(() => {});
    canvas.focus({ preventScroll: true });
  });
} else {
  btnFullscreen.hidden = true;
}

// Frame loop with background processing hygiene
function frame(nowMs) {
  if (!loopRunning) return;
  const dt = Math.min(0.1, Math.max(0, (nowMs - lastFrameMs) / 1000));
  lastFrameMs = nowMs;
  stepFrame(dt);
  drawFrame();
  rafId = requestAnimationFrame(frame);
}

function updateLoopState() {
  const shouldRun = !pageHidden && !containerSkipped;
  if (shouldRun && !loopRunning) {
    loopRunning = true;
    lastFrameMs = performance.now();
    sound.resume();
    rafId = requestAnimationFrame(frame);
  } else if (!shouldRun && loopRunning) {
    loopRunning = false;
    cancelAnimationFrame(rafId);
    sound.pause();
  }
}

document.addEventListener('visibilitychange', () => {
  pageHidden = document.hidden;
  updateLoopState();
});

if ('contentVisibility' in document.documentElement.style) {
  stageEl.addEventListener('contentvisibilityautostatechange', (ev) => {
    containerSkipped = Boolean(ev.skipped);
    updateLoopState();
  });
} else if (typeof IntersectionObserver === 'function') {
  const io = new IntersectionObserver(
    (entries) => {
      containerSkipped = !entries[0]?.isIntersecting;
      updateLoopState();
    },
    { rootMargin: '200px' }
  );
  io.observe(stageEl);
}

if (typeof ResizeObserver === 'function') {
  new ResizeObserver(() => resizeCanvas()).observe(canvas);
} else {
  window.addEventListener('resize', resizeCanvas);
}

if (btnHome) {
  const showHome =
    window.self === window.top && window.location.pathname.endsWith('/play.html');
  btnHome.hidden = !showHome;
}

// URL presets for shareable arena links and demo views
function applyQueryPresets() {
  const params = new URLSearchParams(window.location.search);
  const mapParam = params.get('map')?.toLowerCase();
  if (mapParam === 'canyon') arenaMap = ArenaMap.CANYON;
  else if (mapParam === 'carrier') arenaMap = ArenaMap.CARRIER;
  else if (mapParam === 'airfield') arenaMap = ArenaMap.AIRFIELD;

  const skyParam = params.get('sky')?.toLowerCase();
  if (skyParam === 'sunset') skyTheme = findSkyTheme('SUNSET_ACE');
  else if (skyParam === 'storm') skyTheme = findSkyTheme('STORM_FRONT');
  else if (skyParam === 'night') skyTheme = findSkyTheme('NIGHT_PATROL');
  else if (skyParam === 'cobalt') skyTheme = findSkyTheme('CLASSIC_COBALT');

  if (params.get('balloons') === '1') model.balloonsEnabled = true;
  else if (params.get('balloons') === '0') model.balloonsEnabled = false;

  if (params.get('teams') === '1') model.teamPlay = true;
  else if (params.get('teams') === '0') model.teamPlay = false;

  if (params.get('wind') === '1') model.arenaTwist = ArenaTwist.DYNAMIC_WIND;
  else if (params.get('wind') === '0') model.arenaTwist = ArenaTwist.STANDARD;

  model.resetMatch(arenaMap);

  const demoRaw = params.get('demo');
  if (demoRaw !== null) {
    const ticks = Math.max(0, Math.min(2000, parseInt(demoRaw, 10) || 0));
    seatKinds = [SeatKind.BOT_ACE, SeatKind.BOT_NORMAL, SeatKind.BOT_NORMAL, SeatKind.BOT_EASY];
    syncSeatActive();
    effects.reset();
    const seed = 0x2026cafe;
    botPilot.reset(seed);
    simTick = 0;
    simAcc = 0;
    model.startMatch(arenaMap, seed);
    prevPlanes = model.snapshotPlanes();
    screen = 'PLAYING';
    paused = false;

    for (let i = 0; i < ticks; i++) {
      stepSimulation();
      effects.step(FIXED_STEP, skyTheme, currentWindNorm(), reducedMotion);
      const baseDir = model.arenaTwist === ArenaTwist.DYNAMIC_WIND ? currentWindNorm() * 3.8 : -1.0;
      for (const cl of clouds) {
        cl.x += cl.speed * skyTheme.cloudSpeedMult * baseDir * FIXED_STEP;
        if (cl.x < -0.15) cl.x += 1.3;
        if (cl.x > 1.15) cl.x -= 1.3;
      }
      pulsePhase += FIXED_STEP;
      if (model.phase !== MatchPhase.RUNNING) break;
    }
    if (params.get('freeze') === '1') demoFrozen = true;
    return;
  }

  if (params.get('screen') === 'lobby') {
    screen = 'LOBBY';
  }
}

// Boot
loadPrefs();
applyQueryPresets();
syncSeatActive();
refreshConnectedPads();
syncToolbar();
resizeCanvas();
updateLoopState();
if (demoFrozen) drawFrame();
