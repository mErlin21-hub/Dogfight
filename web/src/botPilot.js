/**
 * 1:1 ES module port of BotPilot.java: smooth anti-twitch steering, zero-drag shallow climbs,
 * shuffled staggered launches, high-altitude zooms, CPA plane + balloon collision avoidance,
 * difficulty tiers (EASY / NORMAL / ACE), and opportunistic stall-recovery fire.
 */

import { INPUT_NONE, PlanePhase, teamID } from './combatModel.js';
import { Mode, headingNibble } from './flightModel.js';

export const BotDifficulty = Object.freeze({
  EASY: Object.freeze({
    id: 'EASY',
    label: 'AI BOT · EASY',
    shortTag: 'EASY',
    reactLo: 16,
    reactHi: 24,
    aimDrift: 0.22,
    leadMult: 0.55,
    fireLo: 38,
    fireHi: 68,
    recFireLo: 28,
    recFireHi: 46,
    zoomLo: 0.22,
    zoomHi: 0.4,
  }),
  NORMAL: Object.freeze({
    id: 'NORMAL',
    label: 'AI BOT · NORMAL',
    shortTag: 'BOT',
    reactLo: 10,
    reactHi: 17,
    aimDrift: 0.1,
    leadMult: 1.0,
    fireLo: 22,
    fireHi: 46,
    recFireLo: 16,
    recFireHi: 30,
    zoomLo: 0.28,
    zoomHi: 0.58,
  }),
  ACE: Object.freeze({
    id: 'ACE',
    label: 'AI BOT · ACE',
    shortTag: 'ACE',
    reactLo: 6,
    reactHi: 10,
    aimDrift: 0.04,
    leadMult: 1.2,
    fireLo: 12,
    fireHi: 24,
    recFireLo: 10,
    recFireHi: 18,
    zoomLo: 0.45,
    zoomHi: 0.72,
  }),
});

const Maneuver = Object.freeze({
  CLIMB_OUT: 'CLIMB_OUT',
  HIGH_ZOOM: 'HIGH_ZOOM',
  PURSUE: 'PURSUE',
  SWEEPING_TURN: 'SWEEPING_TURN',
  CRUISE: 'CRUISE',
  EVADE: 'EVADE',
});

const HANGAR_BANDS = [
  [0, 140],
  [830, 1090],
  [1780, 1920],
];
const ARENA_W = 1920.0;
const HALF_W = 960.0;

function makeRng(seed) {
  let a = seed >>> 0;
  return {
    next() {
      a = (a + 0x6d2b79f5) >>> 0;
      let t = Math.imul(a ^ (a >>> 15), 1 | a);
      t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    },
    randInt(lo, hi) {
      if (hi <= lo) return lo;
      return lo + Math.floor(this.next() * (hi - lo + 1));
    },
    randDouble(lo, hi) {
      return lo + (hi - lo) * this.next();
    },
  };
}

function wrappedVec(ox, oy, dx, dy) {
  let vx = dx - ox;
  if (vx > HALF_W) vx -= ARENA_W;
  else if (vx < -HALF_W) vx += ARENA_W;
  return [vx, dy - oy];
}

function wrapAngle(a) {
  while (a <= -Math.PI) a += Math.PI * 2;
  while (a > Math.PI) a -= Math.PI * 2;
  return a;
}

export class BotPilot {
  constructor(seed = 1234567) {
    this.seed = seed >>> 0;
    this.brains = new Map();
    this.launchSchedule = new Map();
  }

  reset(newSeed) {
    this.seed = newSeed >>> 0;
    this.brains.clear();
    this.launchSchedule.clear();
  }

  decide(playerID, model, diff, tick) {
    const me = model.planes[playerID];
    if (!me || !me.isAlive) return INPUT_NONE;

    this.#ensureSchedule();
    let b = this.brains.get(playerID);
    if (!b) {
      const mixed = (this.seed ^ Math.imul(playerID + 1, 0x9e3779b1) ^ 0x85ebca6b) >>> 0;
      const rng = makeRng(mixed);
      b = {
        rng,
        hasLaunchedOnce: false,
        lastMode: Mode.INACTIVE,
        launchDelay: 0,
        extraRunwaySpeed: rng.randInt(0, 20),
        preferredAltitude: rng.randDouble(500, 820),
        zoomTendency: rng.randDouble(diff.zoomLo, diff.zoomHi),
        maneuver: Maneuver.CRUISE,
        manTargetY: 600,
        manDir: 1,
        manEvadeAngle: 0,
        manTargetID: null,
        manTicksLeft: 30,
        heldTurn: 0,
        lastNonZeroTurn: 0,
        turnLock: 0,
        straightLock: 0,
        reversalCooldown: 0,
        reactionCooldown: 0,
        burstRemaining: 0,
        fireCooldown: rng.randInt(diff.fireLo, diff.fireHi),
        aimPhase: rng.randDouble(0, Math.PI * 2),
      };
      this.brains.set(playerID, b);
    }

    const out = this.#decideOriginal(me, model, diff, tick, b);
    b.lastMode = me.orig.mode;
    return out;
  }

  #ensureSchedule() {
    if (this.launchSchedule.size > 0) return;
    const rng = makeRng((this.seed ^ 0x27d4eb2d) >>> 0);
    const order = [0, 1, 2, 3];
    for (let i = 3; i >= 1; i--) {
      const j = rng.randInt(0, i);
      const tmp = order[i];
      order[i] = order[j];
      order[j] = tmp;
    }
    const slots = [
      [6, 16],
      [26, 40],
      [50, 66],
      [76, 92],
    ];
    for (let i = 0; i < 4; i++) {
      this.launchSchedule.set(order[i], rng.randInt(slots[i][0], slots[i][1]));
    }
  }

  #decideOriginal(me, model, diff, tick, b) {
    const orig = me.orig;
    switch (orig.mode) {
      case Mode.INACTIVE:
      case Mode.EXPLODING:
        b.heldTurn = 0;
        b.lastNonZeroTurn = 0;
        b.turnLock = 0;
        b.straightLock = 0;
        b.reversalCooldown = 0;
        b.burstRemaining = 0;
        return INPUT_NONE;

      case Mode.PRELAUNCH:
        if (b.lastMode !== Mode.PRELAUNCH) {
          if (!b.hasLaunchedOnce) {
            const d = this.launchSchedule.get(me.playerID);
            b.launchDelay = d !== undefined ? d : 12;
            b.hasLaunchedOnce = true;
          } else {
            b.launchDelay = b.rng.randInt(20, 65);
          }
          b.extraRunwaySpeed = b.rng.randInt(0, 20);
          b.heldTurn = 0;
          b.lastNonZeroTurn = 0;
          b.turnLock = 0;
          b.straightLock = 0;
          b.reversalCooldown = 0;
          b.burstRemaining = 0;
        }
        if (b.launchDelay > 0) {
          b.launchDelay--;
          return INPUT_NONE;
        }
        return { turn: 0, fire: true };

      case Mode.RUNWAY: {
        const thresh = 0x0180 + (Math.abs(me.playerID) % 2) * 0x001e + b.extraRunwaySpeed;
        const overhead = this.#isPlaneOverhead(me, model, 175);
        if (orig.speed < thresh || (overhead && orig.speed < 0x0260)) {
          b.heldTurn = 0;
          return INPUT_NONE;
        }
        const nibble = headingNibble(orig.heading);
        const liftTurn = nibble === 0 ? 1 : -1;
        b.maneuver = Maneuver.CLIMB_OUT;
        b.manTargetY = b.rng.randDouble(460, 780);
        b.manTicksLeft = b.rng.randInt(55, 95);
        b.heldTurn = liftTurn;
        b.lastNonZeroTurn = liftTurn;
        b.turnLock = 6;
        b.straightLock = 0;
        return { turn: liftTurn, fire: false };
      }

      case Mode.RECOVERY: {
        b.burstRemaining = 0;
        b.turnLock = 0;
        b.straightLock = 0;
        b.reversalCooldown = 0;
        if (b.lastMode !== Mode.RECOVERY) {
          b.fireCooldown = Math.min(b.fireCooldown, 2);
        }
        if (b.fireCooldown > 0) b.fireCooldown--;
        const cur = headingNibble(orig.heading);
        const cw = (9 - cur + 12) % 12;
        const turn = cw === 0 ? 0 : cw <= 6 ? 1 : -1;
        b.heldTurn = turn;

        let shouldFire = false;
        if (b.fireCooldown === 0) {
          const myTeam = teamID(me.playerID);
          for (const o of model.planes) {
            if (o.playerID === me.playerID || !o.isAlive) continue;
            if (model.teamPlay && teamID(o.playerID) === myTeam) continue;
            const v = wrappedVec(me.x, me.y, o.x, o.y);
            const d = Math.hypot(v[0], v[1]);
            if (
              d < 740 &&
              Math.abs(wrapAngle(Math.atan2(v[1], v[0]) - me.angle)) < 0.28 &&
              !(model.teamPlay && this.#isTeammateInCone(me, model, d, 0.24))
            ) {
              shouldFire = true;
              b.fireCooldown = b.rng.randInt(diff.recFireLo, diff.recFireHi);
              break;
            }
          }
        }
        if (!shouldFire && b.fireCooldown === 0) {
          for (const bal of model.balloons) {
            if (!bal.isAlive) continue;
            const v = wrappedVec(me.x, me.y, bal.x, bal.y);
            const d = Math.hypot(v[0], v[1]);
            if (d < 740 && Math.abs(wrapAngle(Math.atan2(v[1], v[0]) - me.angle)) < 0.28) {
              shouldFire = true;
              b.fireCooldown = b.rng.randInt(diff.recFireLo, diff.recFireHi);
              break;
            }
          }
        }
        return { turn, fire: shouldFire };
      }

      case Mode.FLIGHT:
      default:
        return this.#decideFlight(me, model, diff, tick, b);
    }
  }

  #decideFlight(me, model, diff, tick, b) {
    const angle = me.angle;
    const facesRight = Math.cos(angle) >= 0;
    const nibble = headingNibble(me.orig.heading);

    if (b.turnLock > 0) b.turnLock--;
    if (b.straightLock > 0) b.straightLock--;
    if (b.reversalCooldown > 0) b.reversalCooldown--;
    if (b.reactionCooldown > 0) b.reactionCooldown--;
    if (b.fireCooldown > 0) b.fireCooldown--;

    if (b.lastMode === Mode.RECOVERY) {
      b.maneuver = Maneuver.HIGH_ZOOM;
      b.manTargetY = b.rng.randDouble(560, 820);
      b.manTicksLeft = b.rng.randInt(60, 100);
      b.straightLock = 0;
    }
    if (b.manTicksLeft > 0) b.manTicksLeft--;

    const avoid = this.#computeAvoidance(me, model, facesRight);
    if (avoid !== null && (b.maneuver !== Maneuver.EVADE || b.manTicksLeft < 10)) {
      b.maneuver = Maneuver.EVADE;
      b.manEvadeAngle = avoid;
      b.manTicksLeft = b.rng.randInt(22, 34);
    }

    const planeTarget = this.#selectTarget(me, model, b);
    const balTarget = this.#selectBalloonTarget(me, model);
    let hasAim = false;
    let targetAirborne = false;
    let headOnClose = false;
    let targetDist = Number.MAX_VALUE;
    let aimErr = Math.PI;
    let directAngle = angle;

    let preferBal = false;
    if (balTarget !== null) {
      if (planeTarget === null) preferBal = true;
      else {
        const pv = wrappedVec(me.x, me.y, planeTarget.x, planeTarget.y);
        const bv = wrappedVec(me.x, me.y, balTarget.x, balTarget.y);
        preferBal = Math.hypot(bv[0], bv[1]) < Math.hypot(pv[0], pv[1]) * 0.9;
      }
    }

    if (preferBal && balTarget !== null) {
      hasAim = true;
      targetAirborne = true;
      const v = wrappedVec(me.x, me.y, balTarget.x, balTarget.y);
      targetDist = Math.hypot(v[0], v[1]);
      directAngle = Math.atan2(v[1], v[0]);
      aimErr = wrapAngle(directAngle - angle);
    } else if (planeTarget !== null) {
      hasAim = true;
      targetAirborne =
        planeTarget.phase === PlanePhase.FLYING || planeTarget.phase === PlanePhase.RECOVERY;
      const v = wrappedVec(me.x, me.y, planeTarget.x, planeTarget.y);
      targetDist = Math.hypot(v[0], v[1]);
      const lead = Math.min(0.35, targetDist / 980.0) * diff.leadMult;
      const av = wrappedVec(
        me.x,
        me.y,
        planeTarget.x + planeTarget.vx * lead * 10.0,
        planeTarget.y + planeTarget.vy * lead * 10.0
      );
      directAngle = Math.atan2(av[1], av[0]);
      aimErr = wrapAngle(directAngle - angle);
      headOnClose =
        targetAirborne && targetDist < 220 && me.vx * planeTarget.vx + me.vy * planeTarget.vy < 0;
    }

    if (headOnClose && b.maneuver !== Maneuver.EVADE) {
      const up = me.y < 320 || (me.y <= 760 && me.playerID % 2 === 0);
      b.maneuver = Maneuver.EVADE;
      b.manEvadeAngle = up
        ? facesRight
          ? 0.56
          : Math.PI - 0.56
        : facesRight
          ? -0.56
          : -(Math.PI - 0.56);
      b.manTicksLeft = b.rng.randInt(20, 32);
    }

    this.#transitionManeuver(me, planeTarget, b);

    const steepClimb = nibble >= 2 && nibble <= 4;
    let urgentAngle = null;
    if (Math.sin(angle) < -0.5 && me.y < 490) urgentAngle = facesRight ? 0.5 : Math.PI - 0.5;
    else if (me.y < 180) urgentAngle = facesRight ? 0.54 : Math.PI - 0.54;
    else if (b.maneuver === Maneuver.EVADE) urgentAngle = b.manEvadeAngle;
    else if (this.#isNearGround(me.x, me.y, angle)) urgentAngle = facesRight ? 0.54 : Math.PI - 0.54;
    else if (me.y > 885 && Math.sin(angle) > 0.1)
      urgentAngle = facesRight ? -0.45 : -(Math.PI - 0.45);
    else if (steepClimb && me.orig.speed < 0x01a2) urgentAngle = facesRight ? 0.25 : Math.PI - 0.25;

    let rawTurn = 0;
    let urgent = false;
    let forceSweep = false;
    let holdZero = false;

    if (urgentAngle !== null) {
      urgent = true;
      if (
        Math.sin(urgentAngle) > 0.2 &&
        me.orig.speed < 0x01c0 &&
        ((facesRight && nibble === 5) || (!facesRight && nibble === 1))
      ) {
        holdZero = true;
        rawTurn = 0;
      } else {
        rawTurn = this.#rawHyst(wrapAngle(urgentAngle - angle), b.heldTurn);
      }
    } else {
      switch (b.maneuver) {
        case Maneuver.CLIMB_OUT:
        case Maneuver.HIGH_ZOOM: {
          const dy = b.manTargetY - me.y;
          if (dy > 30) {
            if ((facesRight && nibble === 5) || (!facesRight && nibble === 1)) {
              holdZero = true;
              rawTurn = 0;
            } else if (facesRight) {
              rawTurn = nibble >= 2 && nibble <= 4 ? 1 : -1;
            } else {
              rawTurn = nibble >= 2 && nibble <= 4 ? -1 : 1;
            }
          } else if (dy < -60) {
            const des = facesRight ? -0.35 : -(Math.PI - 0.35);
            rawTurn = this.#rawHyst(wrapAngle(des - angle), b.heldTurn);
          } else {
            rawTurn = this.#rawHyst(wrapAngle((facesRight ? 0 : Math.PI) - angle), b.heldTurn);
          }
          break;
        }
        case Maneuver.SWEEPING_TURN:
          forceSweep = true;
          rawTurn = b.manDir;
          break;
        case Maneuver.CRUISE: {
          const p = Math.max(-0.5, Math.min(0.5, (b.manTargetY - me.y) / 280.0));
          const des = facesRight ? p : p >= 0 ? Math.PI - p : -(Math.PI + p);
          rawTurn = this.#rawHyst(wrapAngle(des - angle), b.heldTurn);
          break;
        }
        case Maneuver.PURSUE:
        default:
          if (b.reactionCooldown > 0) {
            rawTurn = b.heldTurn;
          } else {
            b.reactionCooldown = b.rng.randInt(diff.reactLo, diff.reactHi);
            const des = hasAim
              ? directAngle + Math.sin(tick * 0.02 + b.aimPhase) * diff.aimDrift
              : Math.atan2(b.preferredAltitude - me.y, facesRight ? 420 : -420);
            rawTurn = this.#rawHyst(wrapAngle(des - angle), b.heldTurn);
          }
          break;
      }
    }

    let turn;
    if (holdZero) {
      if (b.heldTurn !== 0) b.reversalCooldown = Math.max(b.reversalCooldown, 3);
      b.heldTurn = 0;
      b.turnLock = 0;
      turn = 0;
    } else {
      turn = this.#smoothTurn(rawTurn, urgent, forceSweep, b);
    }

    const safeState = b.maneuver !== Maneuver.CLIMB_OUT && b.maneuver !== Maneuver.EVADE;
    const canEngage =
      safeState &&
      hasAim &&
      targetAirborne &&
      targetDist > 130 &&
      targetDist < 740 &&
      Math.abs(aimErr) < (diff.id === 'ACE' ? 0.3 : 0.28) &&
      !(model.teamPlay && this.#isTeammateInCone(me, model, targetDist, 0.24));

    let fire = false;
    if (b.burstRemaining > 0) {
      if (canEngage) {
        fire = true;
        b.burstRemaining--;
        if (b.burstRemaining === 0) b.fireCooldown = b.rng.randInt(diff.fireLo, diff.fireHi);
      } else {
        b.burstRemaining = 0;
        b.fireCooldown = Math.max(b.fireCooldown, 14);
      }
    } else if (canEngage && b.fireCooldown === 0) {
      fire = true;
      const len = diff.id === 'ACE' ? b.rng.randInt(1, 3) : b.rng.randInt(1, 2);
      b.burstRemaining = len - 1;
      if (b.burstRemaining === 0) b.fireCooldown = b.rng.randInt(diff.fireLo, diff.fireHi);
    }

    return { turn, fire };
  }

  #transitionManeuver(me, target, b) {
    switch (b.maneuver) {
      case Maneuver.CLIMB_OUT:
        if (b.manTicksLeft === 0 || me.y >= b.manTargetY - 25) {
          if (b.rng.randDouble(0, 1) < b.zoomTendency) {
            b.maneuver = Maneuver.HIGH_ZOOM;
            b.manTargetY = b.rng.randDouble(680, 860);
            b.manTicksLeft = b.rng.randInt(55, 95);
          } else {
            b.maneuver = Maneuver.CRUISE;
            b.manTargetY = b.rng.randDouble(480, 800);
            b.manTicksLeft = b.rng.randInt(25, 50);
          }
        }
        break;
      case Maneuver.HIGH_ZOOM:
        if (b.manTicksLeft === 0 || me.y >= b.manTargetY - 20) {
          if (target !== null && b.rng.randDouble(0, 1) < 0.72) {
            b.maneuver = Maneuver.PURSUE;
            b.manTargetID = target.playerID;
            b.manTicksLeft = b.rng.randInt(55, 110);
          } else {
            b.maneuver = Maneuver.SWEEPING_TURN;
            b.manDir = b.rng.randInt(0, 1) === 0 ? -1 : 1;
            b.manTicksLeft = b.rng.randInt(14, 26);
          }
        }
        break;
      case Maneuver.EVADE:
        if (b.manTicksLeft === 0) {
          const r = b.rng.randDouble(0, 1);
          if (r < b.zoomTendency) {
            b.maneuver = Maneuver.HIGH_ZOOM;
            b.manTargetY = b.rng.randDouble(680, 860);
            b.manTicksLeft = b.rng.randInt(55, 95);
          } else if (r < b.zoomTendency + 0.3) {
            b.maneuver = Maneuver.CRUISE;
            b.manTargetY = b.rng.randDouble(460, 800);
            b.manTicksLeft = b.rng.randInt(25, 55);
          } else {
            b.maneuver = Maneuver.PURSUE;
            b.manTargetID = target !== null ? target.playerID : null;
            b.manTicksLeft = b.rng.randInt(50, 95);
          }
        }
        break;
      case Maneuver.SWEEPING_TURN:
        if (b.manTicksLeft === 0) {
          if (me.y < 520 && b.rng.randDouble(0, 1) < b.zoomTendency + 0.15) {
            b.maneuver = Maneuver.HIGH_ZOOM;
            b.manTargetY = b.rng.randDouble(680, 860);
            b.manTicksLeft = b.rng.randInt(55, 95);
          } else if (b.rng.randDouble(0, 1) < 0.65) {
            b.maneuver = Maneuver.PURSUE;
            b.manTargetID = target !== null ? target.playerID : null;
            b.manTicksLeft = b.rng.randInt(55, 105);
          } else {
            b.maneuver = Maneuver.CRUISE;
            b.manTargetY = b.rng.randDouble(460, 820);
            b.manTicksLeft = b.rng.randInt(25, 55);
          }
        }
        break;
      case Maneuver.CRUISE:
        if (b.manTicksLeft === 0) {
          const r = b.rng.randDouble(0, 1);
          if (me.y < 500 && r < b.zoomTendency + 0.25) {
            b.maneuver = Maneuver.HIGH_ZOOM;
            b.manTargetY = b.rng.randDouble(680, 860);
            b.manTicksLeft = b.rng.randInt(55, 95);
          } else if (r < 0.22) {
            b.maneuver = Maneuver.SWEEPING_TURN;
            b.manDir = b.rng.randInt(0, 1) === 0 ? -1 : 1;
            b.manTicksLeft = b.rng.randInt(14, 28);
          } else {
            b.maneuver = Maneuver.PURSUE;
            b.manTargetID = target !== null ? target.playerID : null;
            b.manTicksLeft = b.rng.randInt(55, 110);
          }
        }
        break;
      case Maneuver.PURSUE:
        if (b.manTicksLeft === 0) {
          const r = b.rng.randDouble(0, 1);
          if (r < b.zoomTendency) {
            b.maneuver = Maneuver.HIGH_ZOOM;
            b.manTargetY = b.rng.randDouble(680, 860);
            b.manTicksLeft = b.rng.randInt(55, 100);
          } else if (r < b.zoomTendency + 0.28) {
            b.maneuver = Maneuver.SWEEPING_TURN;
            b.manDir = b.rng.randInt(0, 1) === 0 ? -1 : 1;
            b.manTicksLeft = b.rng.randInt(14, 28);
          } else {
            b.maneuver = Maneuver.CRUISE;
            b.manTargetY = b.rng.randDouble(480, 820);
            b.manTicksLeft = b.rng.randInt(25, 55);
          }
        }
        break;
    }
  }

  #smoothTurn(desired, urgent, forceSweep, b) {
    if (b.reversalCooldown > 0 && desired !== 0 && desired !== b.lastNonZeroTurn) {
      b.heldTurn = 0;
      return 0;
    }
    if (forceSweep) {
      if (b.heldTurn !== 0 && desired !== 0 && desired !== b.heldTurn) {
        b.heldTurn = 0;
        b.reversalCooldown = 3;
        return 0;
      }
      b.heldTurn = desired;
      if (desired !== 0) {
        b.lastNonZeroTurn = desired;
        b.turnLock = Math.max(b.turnLock, 6);
      }
      return desired;
    }
    if (b.heldTurn !== 0 && b.turnLock > 0) return b.heldTurn;
    if (b.heldTurn === 0) {
      if (desired === 0) return 0;
      if (!urgent && b.straightLock > 0) return 0;
      if (b.lastNonZeroTurn !== 0 && desired !== b.lastNonZeroTurn && b.reversalCooldown > 0) {
        return 0;
      }
      b.heldTurn = desired;
      b.lastNonZeroTurn = desired;
      b.turnLock = urgent ? 6 : b.rng.randInt(7, 13);
      return desired;
    }
    if (desired === 0) {
      b.heldTurn = 0;
      b.straightLock = b.rng.randInt(10, 24);
      b.reversalCooldown = Math.max(b.reversalCooldown, 3);
      return 0;
    }
    if (desired !== b.heldTurn) {
      b.heldTurn = 0;
      b.straightLock = Math.max(b.straightLock, 3);
      b.reversalCooldown = 3;
      return 0;
    }
    b.turnLock = urgent ? 6 : b.rng.randInt(5, 9);
    return desired;
  }

  #rawHyst(err, held) {
    const a = Math.abs(err);
    if (held === 0) return a <= 0.45 ? 0 : err > 0 ? -1 : 1;
    return a <= 0.22 ? 0 : err > 0 ? -1 : 1;
  }

  #computeAvoidance(me, model, facesRight) {
    let bestScore = Number.MAX_VALUE;
    let bestAngle = null;
    const climb = facesRight ? 0.56 : Math.PI - 0.56;
    const dive = facesRight ? -0.56 : -(Math.PI - 0.56);
    const level = facesRight ? 0.0 : Math.PI;

    for (const o of model.planes) {
      if (o.playerID === me.playerID || !o.isAlive) continue;
      if (o.phase !== PlanePhase.FLYING && o.phase !== PlanePhase.RECOVERY) continue;
      const rel = wrappedVec(me.x, me.y, o.x, o.y);
      const curDist = Math.hypot(rel[0], rel[1]);
      const rvx = o.vx - me.vx;
      const rvy = o.vy - me.vy;
      const rs2 = rvx * rvx + rvy * rvy;
      const t = rs2 > 1e-4 ? Math.max(0, Math.min(28, -(rel[0] * rvx + rel[1] * rvy) / rs2)) : 0;
      const cpa = Math.hypot(rel[0] + rvx * t, rel[1] + rvy * t);
      if (!(curDist < 185 || (t > 0 && t < 26 && cpa < 135))) continue;
      const score = Math.min(curDist, cpa);
      if (score >= bestScore) continue;
      bestScore = score;
      if (me.y < 290) {
        bestAngle =
          me.y >= 185 && (rel[1] > 15 || (Math.abs(rel[1]) <= 15 && me.playerID % 2 !== 0))
            ? level
            : climb;
      } else if (me.y > 760) bestAngle = dive;
      else if (Math.abs(rel[1]) > 20) bestAngle = rel[1] < 0 ? climb : dive;
      else bestAngle = me.playerID % 2 === 0 ? climb : dive;
    }

    for (const bal of model.balloons) {
      if (!bal.isAlive) continue;
      const rel = wrappedVec(me.x, me.y, bal.x, bal.y);
      const curDist = Math.hypot(rel[0], rel[1]);
      const rvx = bal.vx - me.vx;
      const rvy = -me.vy;
      const rs2 = rvx * rvx + rvy * rvy;
      const t = rs2 > 1e-4 ? Math.max(0, Math.min(24, -(rel[0] * rvx + rel[1] * rvy) / rs2)) : 0;
      const cpa = Math.hypot(rel[0] + rvx * t, rel[1] + rvy * t);
      if (!(curDist < bal.radius + 145 || (t > 0 && t < 24 && cpa < bal.radius + 95))) continue;
      const score = Math.min(curDist, cpa);
      if (score >= bestScore) continue;
      bestScore = score;
      bestAngle = me.y < 320 ? climb : me.y > 760 ? dive : rel[1] <= 0 ? climb : dive;
    }
    return bestAngle;
  }

  #isPlaneOverhead(me, model, maxDist) {
    for (const o of model.planes) {
      if (o.playerID === me.playerID || !o.isAlive) continue;
      if (o.phase !== PlanePhase.FLYING && o.phase !== PlanePhase.RECOVERY) continue;
      const v = wrappedVec(me.x, me.y, o.x, o.y);
      if (Math.hypot(v[0], v[1]) < maxDist) return true;
    }
    return false;
  }

  #selectTarget(me, model, b) {
    const myTeam = teamID(me.playerID);
    const enemies = [];
    for (const o of model.planes) {
      if (o.playerID === me.playerID || !o.isAlive) continue;
      if (model.teamPlay && teamID(o.playerID) === myTeam) continue;
      enemies.push(o);
    }
    if (!enemies.length) return null;
    let pool = enemies.filter((o) => o.phase === PlanePhase.FLYING || o.phase === PlanePhase.RECOVERY);
    if (!pool.length) pool = enemies;
    if (b.maneuver === Maneuver.PURSUE && b.manTargetID !== null) {
      const locked = pool.find((o) => o.playerID === b.manTargetID);
      if (locked) return locked;
    }
    pool.sort((a, c) => {
      const va = wrappedVec(me.x, me.y, a.x, a.y);
      const vc = wrappedVec(me.x, me.y, c.x, c.y);
      return Math.hypot(va[0], va[1]) - Math.hypot(vc[0], vc[1]);
    });
    if (pool.length > 1 && b.rng.randDouble(0, 1) < 0.25) return pool[1];
    return pool[0];
  }

  #selectBalloonTarget(me, model) {
    let best = null;
    let bestScore = Number.MAX_VALUE;
    for (const bal of model.balloons) {
      if (!bal.isAlive) continue;
      const v = wrappedVec(me.x, me.y, bal.x, bal.y);
      const score = Math.hypot(v[0], v[1]) * (bal.isZeppelin ? 0.72 : 1.0);
      if (score < bestScore) {
        bestScore = score;
        best = bal;
      }
    }
    return best;
  }

  #isTeammateInCone(me, model, maxDist, maxAngle) {
    const myTeam = teamID(me.playerID);
    for (const o of model.planes) {
      if (o.playerID === me.playerID || !o.isAlive) continue;
      if (teamID(o.playerID) !== myTeam) continue;
      const v = wrappedVec(me.x, me.y, o.x, o.y);
      if (
        Math.hypot(v[0], v[1]) < maxDist &&
        Math.abs(wrapAngle(Math.atan2(v[1], v[0]) - me.angle)) < maxAngle
      ) {
        return true;
      }
    }
    return false;
  }

  #isNearGround(x, y, angle) {
    if (y < 170) return true;
    if (y < 260 && Math.sin(angle) < 0.2) return true;
    if (y < 330 && Math.sin(angle) < -0.15) return true;
    if (y < 290 && Math.sin(angle) < 0.25) {
      for (const band of HANGAR_BANDS) {
        if (x >= band[0] - 150 && x <= band[1] + 150) return true;
      }
    }
    return false;
  }
}
