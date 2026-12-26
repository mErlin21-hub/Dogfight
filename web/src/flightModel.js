/**
 * Exact 1:1 ES module port of FlightModelOriginal.java / FlightModelOriginal.swift:
 * authentic 1994 50 Hz fixed-point physics, 12-heading table, zero-drag shallow climbs,
 * forgiving hitboxes, and 3 symmetric maps.
 */

export const Mode = Object.freeze({
  INACTIVE: 'INACTIVE',
  PRELAUNCH: 'PRELAUNCH',
  RUNWAY: 'RUNWAY',
  FLIGHT: 'FLIGHT',
  RECOVERY: 'RECOVERY',
  EXPLODING: 'EXPLODING',
});

export const ArenaMap = Object.freeze({
  AIRFIELD: 'AIRFIELD',
  CANYON: 'CANYON',
  CARRIER: 'CARRIER',
});

export const ARENA_MAP_ORDER = [ArenaMap.AIRFIELD, ArenaMap.CANYON, ArenaMap.CARRIER];

export const ARENA_MAP_LABELS = Object.freeze({
  [ArenaMap.AIRFIELD]: 'CLASSIC AIRFIELD',
  [ArenaMap.CANYON]: 'TWIN PEAKS CANYON',
  [ArenaMap.CARRIER]: 'OPEN SEA CARRIER',
});

export function nextArenaMap(map) {
  const idx = ARENA_MAP_ORDER.indexOf(map);
  return ARENA_MAP_ORDER[(idx + 1) % ARENA_MAP_ORDER.length];
}

export const WORLD_X_MIN = 0x3700;
export const WORLD_X_MAX = 0xdf00;
export const WORLD_X_SPAN = 0xa800;
export const WORLD_Y_MIN = 0x1200;
export const WORLD_Y_MAX = 0x8600;
export const SCREEN_WIDTH_PIXELS = 336;
export const SCREEN_HEIGHT_PIXELS = 256;
export const ARENA_WIDTH = 1920.0;
export const ARENA_Y_MIN = 90.0;
export const ARENA_Y_MAX = 990.0;
export const PROJECTILE_HORIZONTAL_LIMIT = 0xa780;
export const PROJECTILE_VERTICAL_LIMIT = 0x6f80;
export const PLANE_SPRITE_HALF_EXTENT_FIXED = 6 << 7;

const HANGAR_BOUNDS = [
  { minX: 0, maxX: 12 << 7, minY: 227 << 7, maxY: 238 << 7 },
  { minX: 156 << 7, maxX: 180 << 7, minY: 227 << 7, maxY: 238 << 7 },
  { minX: 324 << 7, maxX: 336 << 7, minY: 227 << 7, maxY: 238 << 7 },
];

const CANYON_OBSTACLE_BOUNDS = [
  { minX: 0, maxX: 12 << 7, minY: 216 << 7, maxY: 238 << 7 },
  { minX: 156 << 7, maxX: 180 << 7, minY: 216 << 7, maxY: 238 << 7 },
  { minX: 324 << 7, maxX: 336 << 7, minY: 216 << 7, maxY: 238 << 7 },
];

const CARRIER_OBSTACLE_BOUNDS = [];

const COLLISION_WORDS = [0x0e22, 0x3244, 0x5488, 0x6910];
const PLAYFIELD1_BITS = [0x0002, 0x0004, 0x0008, 0x0010];

const HEADING_TABLE = [
  [-8, 0], [-7, -4], [-4, -7], [0, -8],
  [4, -7], [7, -4], [8, 0], [7, 4],
  [4, 7], [0, 8], [-4, 7], [-7, 4],
];

const TURN_DELTA_TABLE = [0, 0, -1, -3, -1, 0, 0, 0, 1, 3, 1, 0];

export function obstacleBounds(map) {
  if (map === ArenaMap.CANYON) return CANYON_OBSTACLE_BOUNDS;
  if (map === ArenaMap.CARRIER) return CARRIER_OBSTACLE_BOUNDS;
  return HANGAR_BOUNDS;
}

export function collisionWord(playerID) {
  return COLLISION_WORDS[Math.abs(playerID) % COLLISION_WORDS.length];
}

export function playfield1CollisionBit(playerID) {
  return PLAYFIELD1_BITS[Math.abs(playerID) % PLAYFIELD1_BITS.length];
}

export function headingNibble(heading) {
  const raw = (heading & 0xff) >> 4;
  return Math.max(0, Math.min(HEADING_TABLE.length - 1, raw));
}

export function flightAngle(heading) {
  const v = HEADING_TABLE[headingNibble(heading)];
  return Math.atan2(-v[1], v[0]);
}

export function runwayState(playerID, livesRemaining) {
  const startX = [0x4300, 0x7e80, 0x9700, 0xd280];
  const startH = [0x68, 0x08, 0x68, 0x08];
  const idx = Math.abs(playerID) % 4;
  return {
    x: startX[idx],
    y: WORLD_Y_MAX,
    speed: 0,
    vx: 0,
    vy: 0,
    heading: startH[idx] & 0xff,
    turnInput: 0,
    fireLatch: false,
    counter: 0,
    collisionWord: collisionWord(playerID),
    mode: Mode.PRELAUNCH,
    livesRemaining,
  };
}

export function copyFlightState(s) {
  return {
    x: s.x,
    y: s.y,
    speed: s.speed,
    vx: s.vx,
    vy: s.vy,
    heading: s.heading,
    turnInput: s.turnInput,
    fireLatch: s.fireLatch,
    counter: s.counter,
    collisionWord: s.collisionWord,
    mode: s.mode,
    livesRemaining: s.livesRemaining,
  };
}

function clamp(v, lo, hi) {
  return Math.max(lo, Math.min(hi, v));
}

export class FlightModelOriginal {
  constructor(map = ArenaMap.AIRFIELD) {
    this.map = map;
  }

  wrapWorldX(x) {
    let wrapped = Math.trunc(x);
    while (wrapped < WORLD_X_MIN) wrapped += WORLD_X_SPAN;
    while (wrapped >= WORLD_X_MAX) wrapped -= WORLD_X_SPAN;
    return wrapped;
  }

  overlapsObstacle(state) {
    const centerX = this.wrapWorldX(state.x) - WORLD_X_MIN;
    const centerY = state.y - WORLD_Y_MIN;
    const half = PLANE_SPRITE_HALF_EXTENT_FIXED;
    const minX = centerX - half;
    const maxX = centerX + half;
    const minY = centerY - half;
    const maxY = centerY + half;
    const bounds = obstacleBounds(this.map);
    for (let i = 0; i < bounds.length; i++) {
      const r = bounds[i];
      if (minX < r.maxX && maxX > r.minX && minY < r.maxY && maxY > r.minY) {
        return true;
      }
    }
    return false;
  }

  stepProjectile(p, windFixedX) {
    const nx = p.x + p.vx + Math.trunc(windFixedX);
    const ny = p.y + p.vy;
    if (nx <= 0 || nx >= PROJECTILE_HORIZONTAL_LIMIT || ny < 0 || ny >= PROJECTILE_VERTICAL_LIMIT) {
      return null;
    }
    return { x: nx, y: ny, vx: p.vx, vy: p.vy };
  }

  step(state, input, envMask) {
    const next = copyFlightState(state);
    let enteredStallRecovery = false;
    let enteredExplosion = false;
    let projectile = null;

    next.turnInput = this.#normalizedTurn(input.turnControl);
    next.fireLatch = Boolean(input.thrustPressed);

    switch (next.mode) {
      case Mode.INACTIVE:
        break;
      case Mode.PRELAUNCH:
        if (next.fireLatch) {
          next.mode = Mode.RUNWAY;
          next.speed = 0;
        }
        break;
      case Mode.RUNWAY:
        if (next.turnInput === 0) {
          next.speed = Math.min(next.speed + 0x0005, 0x0300);
          this.#computeVelocity(next);
          next.x += next.vx;
          next.y += next.vy;
          if (this.#collisionTriggered(0x001e, next, envMask)) {
            this.#enterExploding(next);
            enteredExplosion = true;
          }
        } else {
          next.speed = Math.min(next.speed, 0x0180);
          next.mode = Mode.FLIGHT;
          projectile = this.#updateFlight(next, envMask);
          enteredStallRecovery = next.mode === Mode.RECOVERY;
          enteredExplosion = next.mode === Mode.EXPLODING;
        }
        break;
      case Mode.FLIGHT:
        projectile = this.#updateFlight(next, envMask);
        enteredStallRecovery = next.mode === Mode.RECOVERY;
        enteredExplosion = next.mode === Mode.EXPLODING;
        break;
      case Mode.RECOVERY:
        projectile = this.#updateRecovery(next, envMask);
        enteredExplosion = next.mode === Mode.EXPLODING;
        break;
      case Mode.EXPLODING:
        this.#updateExploding(next);
        break;
    }
    return { state: next, enteredStallRecovery, enteredExplosion, projectile };
  }

  #updateFlight(s, envMask) {
    this.#updateHeading(s);
    const nibble = headingNibble(s.heading);
    s.speed += TURN_DELTA_TABLE[nibble];
    const proj = this.#spawnProjectileIfNeeded(s);
    s.speed = Math.min(s.speed, 0x0300);
    this.#computeVelocity(s);
    s.x += s.vx;
    s.y += s.vy;

    if (this.#collisionTriggered(0x7e1e, s, envMask)) {
      this.#enterExploding(s);
      return proj;
    }
    if (s.y < 0x1600) {
      s.speed = 0x0180;
      this.#computeVelocity(s);
      s.vy = 0;
      s.mode = Mode.RECOVERY;
      return proj;
    }
    if (s.speed < 0x0180) {
      s.mode = Mode.RECOVERY;
    }
    return proj;
  }

  #updateRecovery(s, envMask) {
    this.#updateHeading(s);
    const proj = this.#spawnProjectileIfNeeded(s);
    s.x += s.vx;
    s.vy += 1;
    s.y += s.vy;

    if (this.#collisionTriggered(0x7e1e, s, envMask)) {
      this.#enterExploding(s);
      return proj;
    }
    if (s.y < 0x1600 && s.vy < 0) {
      s.vy = 0;
    }
    if (headingNibble(s.heading) === 9 && s.vy * 2 >= 0x0180) {
      s.speed = s.vy * 2;
      s.mode = Mode.FLIGHT;
    }
    return proj;
  }

  #updateExploding(s) {
    // Signed 8-bit heading matches Java (byte) s.heading - 8
    const signedHeading = ((s.heading << 24) >> 24) - 8;
    if (signedHeading >= 0) {
      s.heading = signedHeading & 0xff;
      return;
    }
    s.heading = 0x7f;
    s.counter -= 1;
    if (s.counter >= 0) return;
    if (s.livesRemaining <= 0) {
      s.mode = Mode.INACTIVE;
      return;
    }
    s.livesRemaining -= 1;
    s.mode = Mode.PRELAUNCH;
    s.speed = 0;
    s.vx = 0;
    s.vy = 0;
    s.turnInput = 0;
    s.counter = 0;
  }

  #updateHeading(s) {
    let angle = (s.heading + s.turnInput) & 0xff;
    let nibble = angle >> 4;
    if (nibble === 0x0f) {
      angle = (angle - 0x40) & 0xff;
    } else if (nibble === 0x0c) {
      angle = (angle + 0x40) & 0xff;
    }
    nibble = angle >> 4;
    if (nibble >= HEADING_TABLE.length) {
      angle &= 0x3f;
    }
    s.heading = angle;
  }

  #computeVelocity(s) {
    const vec = HEADING_TABLE[headingNibble(s.heading)];
    s.vx = (s.speed * vec[0]) >> 4;
    s.vy = (s.speed * vec[1]) >> 4;
  }

  #spawnProjectileIfNeeded(s) {
    if (s.counter > 0) {
      s.counter -= 1;
      return null;
    }
    if (!s.fireLatch) return null;
    const vec = HEADING_TABLE[headingNibble(s.heading)];
    s.counter = 0x20;
    const pvx = (0x0400 * vec[0]) >> 4;
    const pvy = (0x0400 * vec[1]) >> 4;
    const noseX = 0x00c0 * vec[0];
    const noseY = 0x00c0 * vec[1];
    const px = this.wrapWorldX(s.x) - WORLD_X_MIN + noseX;
    const py = s.y - WORLD_Y_MIN + noseY;
    if (px <= 0 || px >= PROJECTILE_HORIZONTAL_LIMIT || py < 0 || py >= PROJECTILE_VERTICAL_LIMIT) {
      return null;
    }
    return { x: px, y: py, vx: pvx, vy: pvy };
  }

  #collisionTriggered(testMask, s, envMask) {
    if ((testMask & envMask & s.collisionWord) !== 0) return true;
    return s.y > 0x8600;
  }

  #enterExploding(s) {
    s.mode = Mode.EXPLODING;
    s.counter = 4;
    s.heading = 0x7f;
  }

  #normalizedTurn(value) {
    if (value <= -2) return -4;
    if (value >= 2) return 4;
    return 0;
  }

  toArenaPosition(worldX, worldY) {
    const xRange = WORLD_X_MAX - WORLD_X_MIN;
    const yRange = WORLD_Y_MAX - WORLD_Y_MIN;
    const arenaYRange = ARENA_Y_MAX - ARENA_Y_MIN;
    const xScale = ARENA_WIDTH / xRange;
    const yScale = arenaYRange / yRange;
    const mx = this.#wrappedProjectionX(worldX, xScale);
    const ny = clamp((worldY - WORLD_Y_MIN) * yScale, 0, arenaYRange);
    const my = clamp(ARENA_Y_MAX - ny, ARENA_Y_MIN, ARENA_Y_MAX);
    return [mx, my];
  }

  toArenaVelocity(vx, vy) {
    const xScale = ARENA_WIDTH / (WORLD_X_MAX - WORLD_X_MIN);
    const yScale = (ARENA_Y_MAX - ARENA_Y_MIN) / (WORLD_Y_MAX - WORLD_Y_MIN);
    return [vx * xScale, -vy * yScale];
  }

  toProjectilePosition(p) {
    const xRange = WORLD_X_MAX - WORLD_X_MIN;
    const yRange = WORLD_Y_MAX - WORLD_Y_MIN;
    const arenaYRange = ARENA_Y_MAX - ARENA_Y_MIN;
    const xScale = ARENA_WIDTH / xRange;
    const yScale = arenaYRange / yRange;
    const mx = this.#wrappedProjectionX(p.x + WORLD_X_MIN, xScale);
    const ny = clamp(p.y * yScale, 0, arenaYRange);
    const my = clamp(ARENA_Y_MAX - ny, ARENA_Y_MIN, ARENA_Y_MAX);
    return [mx, my];
  }

  toProjectileVelocity(p) {
    const xScale = ARENA_WIDTH / (WORLD_X_MAX - WORLD_X_MIN);
    const yScale = (ARENA_Y_MAX - ARENA_Y_MIN) / (WORLD_Y_MAX - WORLD_Y_MIN);
    return [p.vx * xScale * 50.0, -p.vy * yScale * 50.0];
  }

  #wrappedProjectionX(worldX, xScale) {
    if (worldX >= WORLD_X_MIN && worldX <= WORLD_X_MAX) {
      return (worldX - WORLD_X_MIN) * xScale;
    }
    const range = WORLD_X_MAX - WORLD_X_MIN;
    let wrapped = (worldX - WORLD_X_MIN) % range;
    if (wrapped < 0) wrapped += range;
    return wrapped * xScale;
  }
}
