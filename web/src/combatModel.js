/**
 * 1:1 ES module port of CombatAndMatchModel.java:
 * FFA & 2v2 Team Play, Standard / Sudden Death / Dynamic Wind, collidable Barrage Balloons
 * & 3-HP Armored Zeppelins awarding +1 LIFE per 5 points, and post-match awards.
 */

import {
  ArenaMap,
  FlightModelOriginal,
  Mode,
  copyFlightState,
  flightAngle,
  playfield1CollisionBit,
  runwayState,
} from './flightModel.js';

export const VictoryMode = Object.freeze({
  LIVES_ELIMINATION: 'LIVES_ELIMINATION',
  KILL_LIMIT: 'KILL_LIMIT',
  TIME_LIMIT: 'TIME_LIMIT',
});

export const VICTORY_MODE_ORDER = [
  VictoryMode.LIVES_ELIMINATION,
  VictoryMode.KILL_LIMIT,
  VictoryMode.TIME_LIMIT,
];

export const VICTORY_MODE_LABELS = Object.freeze({
  [VictoryMode.LIVES_ELIMINATION]: '10 LIVES',
  [VictoryMode.KILL_LIMIT]: '10 KILLS',
  [VictoryMode.TIME_LIMIT]: '3 MIN TIME',
});

export function nextVictoryMode(m) {
  return VICTORY_MODE_ORDER[(VICTORY_MODE_ORDER.indexOf(m) + 1) % VICTORY_MODE_ORDER.length];
}

export const ArenaTwist = Object.freeze({
  STANDARD: 'STANDARD',
  SUDDEN_DEATH: 'SUDDEN_DEATH',
  DYNAMIC_WIND: 'DYNAMIC_WIND',
});

export const ARENA_TWIST_ORDER = [
  ArenaTwist.STANDARD,
  ArenaTwist.SUDDEN_DEATH,
  ArenaTwist.DYNAMIC_WIND,
];

export const ARENA_TWIST_LABELS = Object.freeze({
  [ArenaTwist.STANDARD]: 'STANDARD',
  [ArenaTwist.SUDDEN_DEATH]: 'SUDDEN DEATH (1 LIFE)',
  [ArenaTwist.DYNAMIC_WIND]: 'DYNAMIC WIND',
});

export function nextArenaTwist(t) {
  return ARENA_TWIST_ORDER[(ARENA_TWIST_ORDER.indexOf(t) + 1) % ARENA_TWIST_ORDER.length];
}

export const MatchPhase = Object.freeze({
  WAITING: 'WAITING',
  RUNNING: 'RUNNING',
  FINISHED: 'FINISHED',
});

export const PlanePhase = Object.freeze({
  RUNWAY: 'RUNWAY',
  FLYING: 'FLYING',
  RECOVERY: 'RECOVERY',
  DEAD: 'DEAD',
  ELIMINATED: 'ELIMINATED',
});

export const INPUT_NONE = Object.freeze({ turn: 0, fire: false });
export const ARENA_W = 1920.0;
export const PLANE_RADIUS = 24.0;
export const BULLET_RADIUS = 6.0;
export const BALLOON_POINTS_FOR_EXTRA_LIFE = 5;

export function teamID(playerID) {
  return Math.abs(playerID) % 2;
}

export function teamLabel(tid) {
  return tid === 0 ? 'BLUE + GREEN' : 'ORANGE + PURPLE';
}

function createStats() {
  return { shotsFired: 0, bulletKills: 0, midAirCollisions: 0, environmentCrashes: 0, stalls: 0 };
}

function mulberry32(seed) {
  let a = seed >>> 0;
  return function next() {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function syncFromOrig(plane, origModel) {
  const pos = origModel.toArenaPosition(plane.orig.x, plane.orig.y);
  const vel = origModel.toArenaVelocity(plane.orig.vx, plane.orig.vy);
  plane.x = pos[0];
  plane.y = pos[1];
  plane.vx = vel[0];
  plane.vy = vel[1];
  plane.angle = flightAngle(plane.orig.heading);
}

function makePlane(playerID, origModel, lives) {
  const p = {
    playerID,
    x: 0,
    y: 0,
    vx: 0,
    vy: 0,
    angle: 0,
    orig: runwayState(playerID, lives),
    phase: PlanePhase.RUNWAY,
    isAlive: true,
    score: 0,
    balloonPoints: 0,
    livesRemaining: lives,
  };
  syncFromOrig(p, origModel);
  return p;
}

function copyPlane(p) {
  return {
    playerID: p.playerID,
    x: p.x,
    y: p.y,
    vx: p.vx,
    vy: p.vy,
    angle: p.angle,
    orig: copyFlightState(p.orig),
    phase: p.phase,
    isAlive: p.isAlive,
    score: p.score,
    balloonPoints: p.balloonPoints,
    livesRemaining: p.livesRemaining,
  };
}

function isAirborne(ph) {
  return ph === PlanePhase.FLYING || ph === PlanePhase.RECOVERY;
}

function wrappedDist(x1, y1, x2, y2) {
  const dx = Math.abs(x1 - x2);
  const wx = Math.min(dx, Math.max(0, ARENA_W - dx));
  return Math.hypot(wx, y1 - y2);
}

export class CombatAndMatchModel {
  constructor(seed = 0xd06f1e7) {
    this.origModel = new FlightModelOriginal(ArenaMap.AIRFIELD);
    this.victoryMode = VictoryMode.LIVES_ELIMINATION;
    this.arenaTwist = ArenaTwist.STANDARD;
    this.teamPlay = false;
    this.balloonsEnabled = false;
    this.trainingMode = false;
    this.killLimit = 10;
    this.timeLimit = 180.0;

    this.phase = MatchPhase.WAITING;
    this.timeRemaining = this.timeLimit;
    this.winnerPlayerID = null;
    this.winnerTeamID = null;

    this.seatActive = [true, true, false, false];
    this.planes = [];
    this.bullets = [];
    this.balloons = [];
    this.stats = new Map();
    this.awards = [];

    this.windElapsed = 0;
    this.currentWindFixedPerTick = 0;
    this.#nextBalloonID = 1;
    this.#balloonSpawnCooldown = 0;
    this.#rand = mulberry32(seed);

    this.resetMatch(ArenaMap.AIRFIELD);
  }

  #nextBalloonID;
  #balloonSpawnCooldown;
  #rand;

  #randDouble(lo, hi) {
    return lo + (hi - lo) * this.#rand();
  }

  resetMatch(map) {
    this.origModel.map = map;
    this.planes = [];
    this.bullets = [];
    this.balloons = [];
    this.stats = new Map();
    this.awards = [];
    this.phase = MatchPhase.WAITING;
    this.timeRemaining = this.timeLimit;
    this.winnerPlayerID = null;
    this.winnerTeamID = null;
    this.windElapsed = 0;
    this.currentWindFixedPerTick = 0;
    this.#nextBalloonID = 1;
    this.#balloonSpawnCooldown = 0;
    const lives = this.arenaTwist === ArenaTwist.SUDDEN_DEATH ? 1 : 10;
    for (let i = 0; i < 4; i++) {
      this.planes.push(makePlane(i, this.origModel, lives));
      this.stats.set(i, createStats());
    }
  }

  startMatch(map, seed) {
    if (seed !== undefined) this.#rand = mulberry32(seed);
    this.origModel.map = map;
    this.bullets = [];
    this.balloons = [];
    this.awards = [];
    this.timeRemaining = this.timeLimit;
    this.winnerPlayerID = null;
    this.winnerTeamID = null;
    this.windElapsed = 0;
    this.currentWindFixedPerTick = 0;
    this.#nextBalloonID = 1;
    this.#balloonSpawnCooldown = 0;
    const lives = this.arenaTwist === ArenaTwist.SUDDEN_DEATH ? 1 : 10;
    for (const p of this.planes) {
      this.stats.set(p.playerID, createStats());
      p.score = 0;
      p.balloonPoints = 0;
      if (this.seatActive[p.playerID]) {
        p.orig = runwayState(p.playerID, lives);
        syncFromOrig(p, this.origModel);
        p.phase = PlanePhase.RUNWAY;
        p.isAlive = true;
        p.livesRemaining = lives;
      } else {
        p.orig = runwayState(p.playerID, 0);
        p.orig.mode = Mode.INACTIVE;
        syncFromOrig(p, this.origModel);
        p.phase = PlanePhase.ELIMINATED;
        p.isAlive = false;
        p.livesRemaining = 0;
      }
    }
    this.phase = MatchPhase.RUNNING;
  }

  snapshotPlanes() {
    return this.planes.map(copyPlane);
  }

  step(inputs, dt) {
    const res = {
      hits: [],
      balloonPops: [],
      balloonArmorHits: [],
      extraLivesAwarded: [],
      newBullets: [],
      finished: false,
    };
    if (this.phase !== MatchPhase.RUNNING) return res;

    this.timeRemaining = Math.max(0, this.timeRemaining - dt);

    if (this.arenaTwist === ArenaTwist.DYNAMIC_WIND) {
      this.windElapsed += dt;
      const wave =
        Math.sin(this.windElapsed * 0.11) * 0.72 +
        Math.sin(this.windElapsed * 0.24 + 0.9) * 0.28;
      this.currentWindFixedPerTick = Math.round(wave * 110.0);
    } else {
      this.currentWindFixedPerTick = 0;
    }
    const activeWind = this.currentWindFixedPerTick;

    for (const plane of this.planes) {
      const inp = inputs[plane.playerID] || INPUT_NONE;

      if (plane.isAlive) {
        let activeProj = 0;
        for (const b of this.bullets) {
          if (b.isAlive && b.ownerID === plane.playerID) activeProj++;
        }
        const turnCtrl = inp.turn < -0.05 ? -4 : inp.turn > 0.05 ? 4 : 0;
        const actionAvail =
          plane.orig.mode === Mode.PRELAUNCH ||
          plane.orig.mode === Mode.RUNWAY ||
          activeProj < 2;
        const mask = this.origModel.overlapsObstacle(plane.orig)
          ? playfield1CollisionBit(plane.playerID)
          : 0;
        plane.orig.livesRemaining = plane.livesRemaining;
        const sr = this.origModel.step(
          plane.orig,
          { turnControl: turnCtrl, thrustPressed: Boolean(inp.fire && actionAvail) },
          mask
        );
        const stepped = sr.state;
        if (activeWind !== 0 && (stepped.mode === Mode.FLIGHT || stepped.mode === Mode.RECOVERY)) {
          stepped.x += activeWind;
        }
        stepped.x = this.origModel.wrapWorldX(stepped.x);
        plane.orig = stepped;
        syncFromOrig(plane, this.origModel);
        plane.livesRemaining = stepped.livesRemaining;
        this.#syncPhase(plane);

        if (sr.projectile) {
          const bp = this.origModel.toProjectilePosition(sr.projectile);
          const bv = this.origModel.toProjectileVelocity(sr.projectile);
          const b = {
            ownerID: plane.playerID,
            x: bp[0],
            y: bp[1],
            vx: bv[0],
            vy: bv[1],
            age: 0,
            isAlive: true,
            orig: sr.projectile,
          };
          this.bullets.push(b);
          res.newBullets.push(b);
          this.stats.get(plane.playerID).shotsFired++;
        }
      } else if (plane.orig.mode === Mode.EXPLODING) {
        plane.orig.livesRemaining = plane.livesRemaining;
        const sr = this.origModel.step(plane.orig, { turnControl: 0, thrustPressed: false }, 0);
        plane.orig = sr.state;
        plane.livesRemaining = sr.state.livesRemaining;
        if (
          plane.orig.mode === Mode.INACTIVE ||
          ((plane.orig.mode === Mode.PRELAUNCH || plane.orig.mode === Mode.RUNWAY) &&
            plane.livesRemaining <= 0)
        ) {
          plane.phase = PlanePhase.ELIMINATED;
          plane.isAlive = false;
        } else if (plane.orig.mode === Mode.PRELAUNCH || plane.orig.mode === Mode.RUNWAY) {
          plane.orig = runwayState(plane.playerID, plane.livesRemaining);
          plane.phase = PlanePhase.RUNWAY;
          plane.isAlive = true;
        }
        syncFromOrig(plane, this.origModel);
      }
    }

    // Step bullets
    const bulletWind = Math.trunc(activeWind / 3);
    for (const b of this.bullets) {
      if (!b.isAlive) continue;
      b.age += dt;
      const stepped = this.origModel.stepProjectile(b.orig, bulletWind);
      if (!stepped) {
        b.isAlive = false;
      } else {
        b.orig = stepped;
        const bp = this.origModel.toProjectilePosition(stepped);
        const bv = this.origModel.toProjectileVelocity(stepped);
        b.x = bp[0];
        b.y = bp[1];
        b.vx = bv[0];
        b.vy = bv[1];
      }
    }

    // Plane vs Plane mid-air collisions
    for (let i = 0; i < this.planes.length; i++) {
      for (let j = i + 1; j < this.planes.length; j++) {
        const a = this.planes[i];
        const b = this.planes[j];
        if (!a.isAlive || !b.isAlive || !isAirborne(a.phase) || !isAirborne(b.phase)) continue;
        if (this.teamPlay && teamID(a.playerID) === teamID(b.playerID)) continue;
        if (wrappedDist(a.x, a.y, b.x, b.y) <= PLANE_RADIUS * 2.0) {
          this.#triggerExplosion(a);
          this.#triggerExplosion(b);
          res.hits.push({ shooterID: b.playerID, targetID: a.playerID });
          res.hits.push({ shooterID: a.playerID, targetID: b.playerID });
          this.stats.get(a.playerID).midAirCollisions++;
          this.stats.get(b.playerID).midAirCollisions++;
        }
      }
    }

    // Bullet vs Plane hits
    for (const bullet of this.bullets) {
      if (!bullet.isAlive) continue;
      for (const target of this.planes) {
        if (!target.isAlive || target.playerID === bullet.ownerID) continue;
        if (this.teamPlay && teamID(bullet.ownerID) === teamID(target.playerID)) continue;
        if (Math.hypot(target.x - bullet.x, target.y - bullet.y) <= PLANE_RADIUS + BULLET_RADIUS) {
          bullet.isAlive = false;
          this.#triggerExplosion(target);
          res.hits.push({ shooterID: bullet.ownerID, targetID: target.playerID });
          const shooter = this.planes[bullet.ownerID];
          if (shooter) {
            shooter.score++;
            this.stats.get(shooter.playerID).bulletKills++;
          }
          break;
        }
      }
    }

    this.bullets = this.bullets.filter((b) => b.isAlive);

    if (this.balloonsEnabled) {
      this.#stepBalloons(activeWind, dt, res);
      this.bullets = this.bullets.filter((b) => b.isAlive);
      this.balloons = this.balloons.filter((b) => b.isAlive);
    }

    this.#checkVictory(res);
    return res;
  }

  #stepBalloons(activeWind, dt, res) {
    this.#balloonSpawnCooldown = Math.max(0, this.#balloonSpawnCooldown - dt);
    const alive = this.balloons.length;
    if (alive < 3 || (alive < 4 && this.#balloonSpawnCooldown <= 0)) {
      const id = this.#nextBalloonID++;
      const isZep = id % 4 === 0;
      const fromLeft = this.#randDouble(0, 1) < 0.5;
      const sx = fromLeft ? 40.0 : ARENA_W - 40.0;
      const spd = isZep ? this.#randDouble(26, 42) : this.#randDouble(38, 68);
      const sy = isZep ? this.#randDouble(660, 830) : this.#randDouble(340, 780);
      this.balloons.push({
        id,
        x: sx,
        y: sy,
        vx: fromLeft ? spd : -spd,
        vy: 0,
        radius: isZep ? 46 : 30,
        hp: isZep ? 3 : 1,
        maxHP: isZep ? 3 : 1,
        points: isZep ? 3 : 1,
        isZeppelin: isZep,
        isAlive: true,
      });
      this.#balloonSpawnCooldown = 1.8;
    }

    const windDriftX = activeWind * 0.45 * dt;
    for (const b of this.balloons) {
      b.x += b.vx * dt + windDriftX;
      if (b.x < 0) b.x += ARENA_W;
      if (b.x > ARENA_W) b.x -= ARENA_W;
      const bob = Math.sin(this.windElapsed * 1.4 + b.id * 1.7) * (b.isZeppelin ? 5.0 : 12.0);
      b.y = Math.min(860, Math.max(310, b.y + bob * dt));
    }

    // Plane vs Balloon collisions
    for (const p of this.planes) {
      if (!p.isAlive || !isAirborne(p.phase)) continue;
      for (const b of this.balloons) {
        if (!b.isAlive) continue;
        if (wrappedDist(p.x, p.y, b.x, b.y) <= PLANE_RADIUS + b.radius * 0.85) {
          this.#triggerExplosion(p);
          this.stats.get(p.playerID).environmentCrashes++;
          b.hp -= 2;
          if (b.hp <= 0) {
            b.isAlive = false;
            res.balloonPops.push({
              shooterID: null,
              x: b.x,
              y: b.y,
              points: 0,
              isZeppelin: b.isZeppelin,
            });
          } else {
            res.balloonArmorHits.push([b.x, b.y]);
          }
          break;
        }
      }
    }

    // Bullet vs Balloon hits -> +1 LIFE every 5 points
    for (const bullet of this.bullets) {
      if (!bullet.isAlive) continue;
      for (const b of this.balloons) {
        if (!b.isAlive) continue;
        if (wrappedDist(bullet.x, bullet.y, b.x, b.y) <= b.radius + BULLET_RADIUS) {
          bullet.isAlive = false;
          b.hp -= 1;
          if (b.hp <= 0) {
            b.isAlive = false;
            res.balloonPops.push({
              shooterID: bullet.ownerID,
              x: b.x,
              y: b.y,
              points: b.points,
              isZeppelin: b.isZeppelin,
            });
            const shooter = this.planes[bullet.ownerID];
            if (shooter) {
              shooter.balloonPoints += b.points;
              while (shooter.balloonPoints >= BALLOON_POINTS_FOR_EXTRA_LIFE) {
                shooter.balloonPoints -= BALLOON_POINTS_FOR_EXTRA_LIFE;
                shooter.livesRemaining += 1;
                shooter.orig.livesRemaining = shooter.livesRemaining;
                res.extraLivesAwarded.push(shooter.playerID);
              }
            }
          } else {
            res.balloonArmorHits.push([b.x, b.y]);
          }
          break;
        }
      }
    }
  }

  spawnTrainingBalloon(x, y, vx = 32) {
    const id = this.#nextBalloonID++;
    const clampedY = Math.min(820, Math.max(320, y));
    this.balloons.push({
      id,
      x: ((x % ARENA_W) + ARENA_W) % ARENA_W,
      y: clampedY,
      vx,
      vy: 0,
      radius: 30,
      hp: 1,
      maxHP: 1,
      points: 1,
      isZeppelin: false,
      isAlive: true,
    });
  }

  #checkVictory(res) {
    if (this.trainingMode) return;
    const activeIDs = [];
    for (let i = 0; i < 4; i++) {
      if (this.seatActive[i]) activeIDs.push(i);
    }

    if (this.teamPlay) {
      if (this.victoryMode === VictoryMode.LIVES_ELIMINATION) {
        const survivingTeams = new Set();
        for (const p of this.planes) {
          if (this.seatActive[p.playerID] && p.livesRemaining > 0) {
            survivingTeams.add(teamID(p.playerID));
          }
        }
        if (survivingTeams.size <= 1) {
          this.winnerTeamID = survivingTeams.size === 0 ? null : survivingTeams.values().next().value;
          this.winnerPlayerID =
            this.winnerTeamID === null ? null : this.#topScorerOnTeam(activeIDs, this.winnerTeamID);
          this.#finish(res, activeIDs);
        }
      } else if (this.victoryMode === VictoryMode.KILL_LIMIT) {
        const ts = this.#teamScores(activeIDs);
        if (ts[0] >= this.killLimit) {
          this.winnerTeamID = 0;
          this.winnerPlayerID = this.#topScorerOnTeam(activeIDs, 0);
          this.#finish(res, activeIDs);
        } else if (ts[1] >= this.killLimit) {
          this.winnerTeamID = 1;
          this.winnerPlayerID = this.#topScorerOnTeam(activeIDs, 1);
          this.#finish(res, activeIDs);
        } else if (this.timeRemaining <= 0) {
          this.winnerTeamID = ts[0] === ts[1] ? null : ts[0] > ts[1] ? 0 : 1;
          this.winnerPlayerID =
            this.winnerTeamID === null ? null : this.#topScorerOnTeam(activeIDs, this.winnerTeamID);
          this.#finish(res, activeIDs);
        }
      } else if (this.victoryMode === VictoryMode.TIME_LIMIT && this.timeRemaining <= 0) {
        const ts = this.#teamScores(activeIDs);
        this.winnerTeamID = ts[0] === ts[1] ? null : ts[0] > ts[1] ? 0 : 1;
        this.winnerPlayerID =
          this.winnerTeamID === null ? null : this.#topScorerOnTeam(activeIDs, this.winnerTeamID);
        this.#finish(res, activeIDs);
      }
    } else {
      if (this.victoryMode === VictoryMode.LIVES_ELIMINATION) {
        const contenders = this.planes.filter((p) => this.seatActive[p.playerID] && p.livesRemaining > 0);
        if (contenders.length <= 1) {
          this.winnerTeamID = null;
          this.winnerPlayerID = contenders.length === 0 ? null : contenders[0].playerID;
          this.#finish(res, activeIDs);
        }
      } else if (this.victoryMode === VictoryMode.KILL_LIMIT) {
        for (const p of this.planes) {
          if (this.seatActive[p.playerID] && p.score >= this.killLimit) {
            this.winnerTeamID = null;
            this.winnerPlayerID = p.playerID;
            this.#finish(res, activeIDs);
            return;
          }
        }
        if (this.timeRemaining <= 0) {
          this.winnerTeamID = null;
          this.winnerPlayerID = this.#topScorer(activeIDs);
          this.#finish(res, activeIDs);
        }
      } else if (this.victoryMode === VictoryMode.TIME_LIMIT && this.timeRemaining <= 0) {
        this.winnerTeamID = null;
        this.winnerPlayerID = this.#topScorer(activeIDs);
        this.#finish(res, activeIDs);
      }
    }
  }

  #finish(res, activeIDs) {
    this.phase = MatchPhase.FINISHED;
    res.finished = true;
    this.#computeAwards(activeIDs);
  }

  #computeAwards(activeIDs) {
    this.awards = [];
    const ids = [...activeIDs].sort((a, b) => a - b);

    let topAce = null;
    let maxKills = 0;
    for (const id of ids) {
      const k = this.stats.get(id).bulletKills;
      if (k > maxKills) {
        maxKills = k;
        topAce = id;
      }
    }
    if (topAce !== null) {
      this.awards.push({
        title: 'TOP ACE',
        playerID: topAce,
        detail: `${maxKills} ${maxKills === 1 ? 'KILL' : 'KILLS'}`,
      });
    }

    let sharp = null;
    let bestAcc = -1;
    for (const id of ids) {
      const st = this.stats.get(id);
      if (st.shotsFired >= 4 && st.bulletKills >= 1) {
        const acc = st.bulletKills / st.shotsFired;
        if (acc > bestAcc) {
          bestAcc = acc;
          sharp = id;
        }
      }
    }
    if (sharp !== null) {
      this.awards.push({
        title: 'SHARPSHOOTER',
        playerID: sharp,
        detail: `${Math.round(bestAcc * 100)}% HIT`,
      });
    }

    let kam = null;
    let maxMid = 0;
    for (const id of ids) {
      const m = this.stats.get(id).midAirCollisions;
      if (m > maxMid) {
        maxMid = m;
        kam = id;
      }
    }
    if (kam !== null) {
      this.awards.push({
        title: 'KAMIKAZE',
        playerID: kam,
        detail: `${maxMid} MID-AIR`,
      });
    }

    let grav = null;
    let maxCr = 1;
    for (const id of ids) {
      const c = this.stats.get(id).environmentCrashes;
      if (c > maxCr) {
        maxCr = c;
        grav = id;
      }
    }
    if (grav !== null) {
      this.awards.push({
        title: "GRAVITY'S FRIEND",
        playerID: grav,
        detail: `${maxCr} CRASHES`,
      });
    }

    if (this.awards.length > 3) this.awards.length = 3;
  }

  #teamScores(activeIDs) {
    const ts = [0, 0];
    for (const p of this.planes) {
      if (activeIDs.includes(p.playerID)) ts[teamID(p.playerID)] += p.score;
    }
    return ts;
  }

  #topScorer(activeIDs) {
    const list = this.planes
      .filter((p) => activeIDs.includes(p.playerID))
      .sort((a, b) => b.score - a.score || a.playerID - b.playerID);
    return list.length ? list[0].playerID : null;
  }

  #topScorerOnTeam(activeIDs, tid) {
    const list = this.planes
      .filter((p) => activeIDs.includes(p.playerID) && teamID(p.playerID) === tid)
      .sort((a, b) => b.score - a.score || a.playerID - b.playerID);
    return list.length ? list[0].playerID : null;
  }

  #triggerExplosion(p) {
    p.orig = {
      x: p.orig.x,
      y: p.orig.y,
      speed: p.orig.speed,
      vx: p.orig.vx,
      vy: p.orig.vy,
      heading: 0x7f,
      turnInput: 0,
      fireLatch: false,
      counter: 4,
      collisionWord: p.orig.collisionWord,
      mode: Mode.EXPLODING,
      livesRemaining: p.livesRemaining,
    };
    p.phase = PlanePhase.DEAD;
    p.isAlive = false;
    p.vx = 0;
    p.vy = 0;
  }

  #syncPhase(p) {
    switch (p.orig.mode) {
      case Mode.INACTIVE:
        p.phase = PlanePhase.ELIMINATED;
        p.isAlive = false;
        break;
      case Mode.PRELAUNCH:
      case Mode.RUNWAY:
        p.phase = PlanePhase.RUNWAY;
        break;
      case Mode.FLIGHT:
        p.phase = PlanePhase.FLYING;
        break;
      case Mode.RECOVERY:
        p.phase = PlanePhase.RECOVERY;
        break;
      case Mode.EXPLODING:
        p.phase = PlanePhase.DEAD;
        p.isAlive = false;
        break;
    }
  }
}
