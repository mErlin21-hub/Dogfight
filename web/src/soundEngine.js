/**
 * Web Audio API mixer reusing all 14 clean-room WAVs with stereo panning
 * and 4 distinct speed-pitched looping engine voices (0x27c - (speed >> 1)).
 */

import { Mode } from './flightModel.js';

const SOUND_FILES = Object.freeze({
  SHOT: './audio/dfx_shot.wav',
  LAUNCH: './audio/dfx_launch.wav',
  RECOVERY: './audio/dfx_recovery.wav',
  ENGINE_RESTART: './audio/dfx_engine_restart.wav',
  CRASH: './audio/dfx_crash.wav',
  HANGAR_CLANG: './audio/dfx_hangar_clang.wav',
  MID_AIR_CRUNCH: './audio/dfx_midair_crunch.wav',
  LAST_LIFE: './audio/dfx_last_life.wav',
  CUE: './audio/dfx_cue.wav',
  ENGINE_0: './audio/dfx_engine_0.wav',
  ENGINE_1: './audio/dfx_engine_1.wav',
  ENGINE_2: './audio/dfx_engine_2.wav',
  ENGINE_3: './audio/dfx_engine_3.wav',
});

const ENGINE_KEYS = ['ENGINE_0', 'ENGINE_1', 'ENGINE_2', 'ENGINE_3'];
const DETUNE = [0.97, 1.0, 1.03, 1.06];

export function panForArenaX(x) {
  const n = (x / 1920.0) * 2.0 - 1.0;
  return Math.max(-1.0, Math.min(1.0, n)) * 0.72;
}

function isEngineRunning(p) {
  return Boolean(p && p.isAlive && (p.orig.mode === Mode.RUNWAY || p.orig.mode === Mode.FLIGHT));
}

export class SoundEngine {
  constructor() {
    this.ctx = null;
    this.master = null;
    this.buffers = new Map();
    this.engineNodes = [null, null, null, null];
    this.engineVolumes = [0, 0, 0, 0];
    this.muted = false;
    this.loadingStarted = false;
    this.unlocked = false;
  }

  unlock() {
    if (typeof window === 'undefined') return;
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;

    if (!this.ctx) {
      this.ctx = new AudioCtx();
      this.master = this.ctx.createGain();
      this.master.gain.value = this.muted ? 0 : 1;
      this.master.connect(this.ctx.destination);
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    this.unlocked = true;
    if (!this.loadingStarted) {
      this.loadingStarted = true;
      this.#preloadAll();
    }
  }

  async #preloadAll() {
    const entries = Object.entries(SOUND_FILES);
    await Promise.all(
      entries.map(async ([key, url]) => {
        try {
          const resp = await fetch(url);
          if (!resp.ok) return;
          const arr = await resp.arrayBuffer();
          if (!this.ctx) return;
          const decoded = await this.ctx.decodeAudioData(arr);
          this.buffers.set(key, decoded);
        } catch {
          // Graceful silence if audio decode/fetch fails.
        }
      })
    );
  }

  isMuted() {
    return this.muted;
  }

  setMuted(m) {
    this.muted = Boolean(m);
    if (this.master && this.ctx) {
      this.master.gain.setTargetAtTime(this.muted ? 0 : 1, this.ctx.currentTime, 0.015);
    }
    if (this.muted) this.silenceEngines();
  }

  #createChain(gainValue, pan) {
    const gain = this.ctx.createGain();
    gain.gain.value = gainValue;
    if (typeof this.ctx.createStereoPanner === 'function') {
      const panner = this.ctx.createStereoPanner();
      panner.pan.value = Math.max(-1, Math.min(1, pan));
      gain.connect(panner);
      panner.connect(this.master);
      return { gain, panner };
    }
    gain.connect(this.master);
    return { gain, panner: null };
  }

  play(event, pan = 0) {
    if (this.muted || !this.ctx || !this.master || this.ctx.state !== 'running') return;
    const buf = this.buffers.get(event);
    if (!buf) return;

    let vol = 0.55;
    switch (event) {
      case 'CUE':
        vol = 0.5;
        break;
      case 'ENGINE_RESTART':
        vol = 0.55;
        break;
      case 'RECOVERY':
        vol = 0.58;
        break;
      case 'HANGAR_CLANG':
        vol = 0.75;
        break;
      case 'MID_AIR_CRUNCH':
        vol = 0.85;
        break;
      case 'CRASH':
        vol = 0.75;
        break;
      case 'SHOT':
        vol = 0.48;
        break;
      default:
        break;
    }

    const src = this.ctx.createBufferSource();
    src.buffer = buf;
    const { gain } = this.#createChain(vol, pan);
    src.connect(gain);
    src.start();
  }

  updateEngines(model, active) {
    if (!this.ctx || !this.master || this.ctx.state !== 'running') return;

    let runningCount = 0;
    if (active && !this.muted) {
      for (const p of model.planes) {
        if (isEngineRunning(p)) runningCount++;
      }
    }
    const baseGain = runningCount > 0 ? 0.14 / Math.sqrt(runningCount) : 0;
    const now = this.ctx.currentTime;

    for (let i = 0; i < 4; i++) {
      const p = model.planes[i];
      const run = active && !this.muted && isEngineRunning(p);
      const target = run ? baseGain : 0;
      const cur = this.engineVolumes[i];
      const next =
        Math.abs(target - cur) < 0.004 ? target : cur + (target - cur) * (run ? 0.25 : 0.4);
      this.engineVolumes[i] = next;

      if (next > 0.004 && p) {
        const pan = panForArenaX(p.x);
        const period = Math.max(200.0, 0x27c - (p.orig.speed >> 1));
        const rate = Math.max(0.75, Math.min(2.0, (0x27c / period) * DETUNE[i]));

        let node = this.engineNodes[i];
        if (!node) {
          const buf = this.buffers.get(ENGINE_KEYS[i]);
          if (!buf) continue;
          const src = this.ctx.createBufferSource();
          src.buffer = buf;
          src.loop = true;
          src.playbackRate.value = rate;
          const chain = this.#createChain(next, pan);
          src.connect(chain.gain);
          src.start();
          this.engineNodes[i] = { src, gain: chain.gain, panner: chain.panner };
        } else {
          node.gain.gain.setTargetAtTime(next, now, 0.02);
          node.src.playbackRate.setTargetAtTime(rate, now, 0.03);
          if (node.panner) node.panner.pan.setTargetAtTime(pan, now, 0.03);
        }
      } else if (this.engineNodes[i]) {
        this.engineNodes[i].gain.gain.setTargetAtTime(0, now, 0.02);
      }
    }
  }

  silenceEngines() {
    if (!this.ctx) return;
    const now = this.ctx.currentTime;
    for (let i = 0; i < 4; i++) {
      this.engineVolumes[i] = 0;
      if (this.engineNodes[i]) {
        this.engineNodes[i].gain.gain.setTargetAtTime(0, now, 0.015);
      }
    }
  }

  pause() {
    this.silenceEngines();
    if (this.ctx && this.ctx.state === 'running') {
      this.ctx.suspend().catch(() => {});
    }
  }

  resume() {
    if (this.unlocked && this.ctx && this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
  }
}
