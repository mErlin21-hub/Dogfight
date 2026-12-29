/**
 * Flight Coach (live context-aware in-flight callouts) and
 * 4-Step Interactive Flight School for beginners.
 * Pure, DOM-free module so both browser rendering and headless Node tests use it directly.
 */

import { Mode, headingNibble } from './flightModel.js';

export const COACH_TAKEOFF_QUIET_COUNT = 2;

export function getCoachLabels(seatKind, keyLayout) {
  if (seatKind === 'GAMEPAD') {
    return { left: 'STICK ←', right: 'STICK →', action: 'A / R2' };
  }
  return {
    left: keyLayout?.leftLabel || 'A',
    right: keyLayout?.rightLabel || 'D',
    action: keyLayout?.actionLabel || 'W',
  };
}

/**
 * Returns a short coaching hint for a single live human plane, or null when no hint is needed.
 */
export function computeFlightCoachHint(plane, seatKind, keyLayout, opts = {}) {
  if (!plane || !plane.isAlive) return null;
  const labels = getCoachLabels(seatKind, keyLayout);
  const mode = plane.orig.mode;
  const showTakeoff = opts.showTakeoff !== false;
  const recoveryFlash = opts.recoveryFlash || 0;

  if (recoveryFlash > 0) {
    return {
      text: 'RECOVERED! LEVEL OUT',
      color: '#75ff4c',
      arrow: null,
      urgent: false,
    };
  }

  if (mode === Mode.RECOVERY) {
    const n = headingNibble(plane.orig.heading);
    if (n === 9) {
      return {
        text: 'HOLD NOSE ↓ DOWN...',
        color: '#ffcf33',
        arrow: 'down',
        urgent: true,
      };
    }
    const cw = (9 - n + 12) % 12;
    const ccw = (n - 9 + 12) % 12;
    const key = cw <= ccw ? labels.right : labels.left;
    return {
      text: `STALL! HOLD [${key}] → NOSE ↓`,
      color: '#ff4f38',
      arrow: 'down',
      urgent: true,
    };
  }

  if (mode === Mode.PRELAUNCH && showTakeoff) {
    return {
      text: `PRESS [${labels.action}] TO LAUNCH`,
      color: '#ffff00',
      arrow: null,
      urgent: false,
    };
  }

  if (mode === Mode.RUNWAY && showTakeoff) {
    const n = headingNibble(plane.orig.heading);
    const pullUpKey = n === 6 ? labels.left : labels.right;
    if (plane.orig.speed < 0x0180) {
      return {
        text: 'ROLLING... BUILD SPEED',
        color: '#9ee8ff',
        arrow: null,
        urgent: false,
      };
    }
    return {
      text: `TAP [${pullUpKey}] TO LIFT OFF`,
      color: '#75ff4c',
      arrow: 'up',
      urgent: false,
    };
  }

  if (mode === Mode.FLIGHT) {
    const n = headingNibble(plane.orig.heading);
    if ((n === 2 || n === 3 || n === 4) && plane.orig.speed < 0x01c5) {
      return {
        text: 'LOW SPEED! LEVEL OUT',
        color: '#ffae2b',
        arrow: null,
        urgent: true,
      };
    }
  }

  return null;
}

export const FLIGHT_SCHOOL_STEPS = Object.freeze([
  { id: 0, shortTitle: 'Takeoff' },
  { id: 1, shortTitle: 'Climb & Dive' },
  { id: 2, shortTitle: 'Stall & Recover' },
  { id: 3, shortTitle: 'Pop Balloon' },
]);

export class FlightSchoolSession {
  constructor() {
    this.active = false;
    this.completed = false;
    this.stepIndex = 0;
    this.savedConfig = null;

    this.takeoffAirTicks = 0;
    this.shallowClimbTicks = 0;
    this.diveTicks = 0;
    this.didShallowClimb = false;
    this.didDive = false;
    this.sawStall = false;

    this.toastText = '';
    this.toastColor = '#75ff4c';
    this.toastTimer = 0;
  }

  start(model, savedConfig) {
    this.active = true;
    this.completed = false;
    this.stepIndex = 0;
    this.savedConfig = savedConfig || null;
    this.#resetStepCounters();
    this.toastText = '';
    this.toastTimer = 0;
    if (model) {
      model.trainingMode = true;
      model.balloonsEnabled = false;
      model.balloons = [];
    }
  }

  stop(model) {
    this.active = false;
    this.completed = false;
    if (model) model.trainingMode = false;
  }

  #resetStepCounters() {
    this.takeoffAirTicks = 0;
    this.shallowClimbTicks = 0;
    this.diveTicks = 0;
    this.didShallowClimb = false;
    this.didDive = false;
    this.sawStall = false;
  }

  #enterStep(idx, model) {
    this.stepIndex = idx;
    this.#resetStepCounters();
    if (idx === 3 && model) {
      model.balloonsEnabled = true;
      model.balloons = [];
      model.spawnTrainingBalloon(1180, 470, -28);
      model.spawnTrainingBalloon(680, 610, 26);
    }
  }

  #showToast(text, color = '#75ff4c', duration = 1.6) {
    this.toastText = text;
    this.toastColor = color;
    this.toastTimer = duration;
  }

  skipStep(model) {
    if (!this.active || this.completed) return false;
    if (this.stepIndex >= FLIGHT_SCHOOL_STEPS.length - 1) {
      this.completed = true;
      this.#showToast('GRADUATED!', '#75ff4c', 2.0);
      return true;
    }
    this.#enterStep(this.stepIndex + 1, model);
    this.#showToast(`STEP ${this.stepIndex + 1}: ${FLIGHT_SCHOOL_STEPS[this.stepIndex].shortTitle.toUpperCase()}`, '#9ee8ff', 1.2);
    return true;
  }

  step(prevPlane, curPlane, stepResult, model, dt) {
    const out = { stepCompleted: false, allCompleted: false };
    if (!this.active || this.completed || !curPlane) return out;

    if (this.toastTimer > 0) {
      this.toastTimer = Math.max(0, this.toastTimer - dt);
      if (this.toastTimer <= 0) this.toastText = '';
    }

    // Infinite lives during Flight School so beginners can learn safely
    curPlane.livesRemaining = 9;
    curPlane.orig.livesRemaining = 9;

    const prevMode = prevPlane ? prevPlane.orig.mode : curPlane.orig.mode;
    const mode = curPlane.orig.mode;
    const nibble = headingNibble(curPlane.orig.heading);

    if (this.stepIndex === 0) {
      // Drill 1: Takeoff safely into flight above y=260 for 30 ticks (0.6s)
      if (mode === Mode.FLIGHT && curPlane.y > 260) {
        this.takeoffAirTicks++;
        if (this.takeoffAirTicks >= 30) {
          out.stepCompleted = true;
          this.#showToast('✓ NICE TAKEOFF!', '#75ff4c', 1.6);
          this.#enterStep(1, model);
        }
      } else if (mode !== Mode.FLIGHT) {
        this.takeoffAirTicks = 0;
      }
    } else if (this.stepIndex === 1) {
      // Drill 2: Shallow climb (nibble 1 or 5) + dive for speed
      if (mode === Mode.FLIGHT) {
        if (nibble === 1 || nibble === 5) {
          this.shallowClimbTicks++;
          if (this.shallowClimbTicks >= 25) this.didShallowClimb = true;
        }
        if (nibble >= 7 && nibble <= 11) {
          this.diveTicks++;
        }
        if (curPlane.orig.speed >= 0x0240 || this.diveTicks >= 15) {
          this.didDive = true;
        }
      }
      if (this.didShallowClimb && this.didDive) {
        out.stepCompleted = true;
        this.#showToast('✓ SPEED CONTROL!', '#75ff4c', 1.6);
        this.#enterStep(2, model);
      }
    } else if (this.stepIndex === 2) {
      // Drill 3: Trigger stall (Mode.RECOVERY), then recover back to Mode.FLIGHT
      if (mode === Mode.RECOVERY) {
        this.sawStall = true;
      }
      if (prevMode === Mode.RECOVERY && mode === Mode.FLIGHT && this.sawStall) {
        out.stepCompleted = true;
        this.#showToast('✓ STALL RECOVERED!', '#75ff4c', 1.8);
        this.#enterStep(3, model);
      } else if (prevMode !== Mode.EXPLODING && mode === Mode.EXPLODING && !out.stepCompleted) {
        this.sawStall = false;
        this.#showToast('Climb higher before stalling — then point nose ↓!', '#ffcf33', 2.8);
      }
    } else if (this.stepIndex === 3) {
      // Drill 4: Shoot down 1 slow Barrage Balloon
      const poppedByP1 = Boolean(
        stepResult &&
          Array.isArray(stepResult.balloonPops) &&
          stepResult.balloonPops.some((pop) => pop.shooterID === 0)
      );
      if (poppedByP1) {
        out.stepCompleted = true;
        out.allCompleted = true;
        this.completed = true;
        this.#showToast('✓ GRADUATED!', '#75ff4c', 2.2);
      } else if (model && model.balloons.length < 2) {
        model.spawnTrainingBalloon(curPlane.x > 960 ? 520 : 1400, 520, curPlane.x > 960 ? 28 : -28);
      }
    }

    return out;
  }

  getBannerInfo(labels) {
    const L = labels || { left: 'A', right: 'D', action: 'W' };
    let instruction = '';
    let subProgress = '';

    if (this.stepIndex === 0) {
      instruction = `Press [${L.action}] to roll, then tap [${L.left}] to lift off`;
      subProgress =
        this.takeoffAirTicks > 0
          ? `Hold flight: ${Math.min(100, Math.round((this.takeoffAirTicks / 30) * 100))}%`
          : '';
    } else if (this.stepIndex === 1) {
      instruction = `Shallow climb (30°) keeps speed · Dive to accelerate`;
      const c = this.didShallowClimb ? '✓ Shallow climb' : `○ Shallow climb (${Math.min(25, this.shallowClimbTicks)}/25)`;
      const d = this.didDive ? '✓ Dive' : '○ Dive for speed';
      subProgress = `${c}   ${d}`;
    } else if (this.stepIndex === 2) {
      instruction = this.sawStall
        ? `STALLING! Rotate nose straight ↓ DOWN until flight returns`
        : `Climb straight up at safe height to stall, then point nose ↓`;
      subProgress = this.sawStall ? '✓ Stalled · Now point nose ↓' : '○ Trigger a stall up high';
    } else if (this.stepIndex === 3) {
      instruction = `Tap [${L.action}] to fire (2 bullets max) and pop a balloon`;
      subProgress = '○ Pop 1 red barrage balloon';
    }

    return {
      stepIndex: this.stepIndex,
      steps: FLIGHT_SCHOOL_STEPS,
      instruction,
      subProgress,
      toastText: this.toastTimer > 0 ? this.toastText : '',
      toastColor: this.toastColor,
      completed: this.completed,
    };
  }
}
