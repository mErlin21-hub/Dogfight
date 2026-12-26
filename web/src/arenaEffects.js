/** Particle system, floating callouts, windsock phase, lightning, and micro screen-shake. */

import { Mode } from './flightModel.js';

function hexToRgb(hex) {
  const n = parseInt(hex.slice(1), 16);
  return `${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}`;
}

export class ArenaEffects {
  constructor() {
    this.particles = [];
    this.callouts = [];
    this.cloudOccupancy = [false, false, false, false];
    this.shakeX = 0;
    this.shakeY = 0;
    this.lightningAlpha = 0;
    this.windsockPhase = 0;
    this.#shakeIntensity = 0;
    this.#lightningCooldown = 5.5;
    this.#lightningTimer = 0;
    this.#trailTick = 0;
  }

  #shakeIntensity;
  #lightningCooldown;
  #lightningTimer;
  #trailTick;

  reset() {
    this.particles = [];
    this.callouts = [];
    this.cloudOccupancy = [false, false, false, false];
    this.#shakeIntensity = 0;
    this.shakeX = 0;
    this.shakeY = 0;
    this.lightningAlpha = 0;
    this.#lightningTimer = 0;
    this.#lightningCooldown = 5.5;
    this.#trailTick = 0;
  }

  #rand(lo, hi) {
    return lo + (hi - lo) * Math.random();
  }

  #add(x, y, vx, vy, life, size, color, kind) {
    if (this.particles.length >= 220) this.particles.shift();
    this.particles.push({ x, y, vx, vy, age: 0, life, size, rgb: hexToRgb(color), kind });
  }

  emitCallout(x, y, text, color) {
    this.callouts.push({ x, y: y + 18, age: 0, life: 1.15, text, rgb: hexToRgb(color) });
  }

  emitMuzzleFlash(x, y, vx, vy) {
    this.#add(x, y, vx * 0.04, vy * 0.04, 0.09, 10, '#fff08c', 'MUZZLE');
    for (let i = 0; i < 2; i++) {
      this.#add(x, y, this.#rand(-60, 60) - vx * 0.06, this.#rand(10, 75), this.#rand(0.28, 0.45), 3, '#ffcc40', 'SPARK');
    }
  }

  emitStallPuff(x, y, vx) {
    for (let i = 0; i < 3; i++) {
      this.#add(
        x + this.#rand(-10, 10),
        y + this.#rand(-8, 8),
        -vx * 0.25 + this.#rand(-24, 24),
        this.#rand(8, 38),
        this.#rand(0.42, 0.72),
        this.#rand(5, 9),
        '#2b2b30',
        'SMOKE'
      );
    }
  }

  emitFlightTrails(p) {
    if (!p.isAlive || p.orig.mode !== Mode.FLIGHT) return;
    this.#trailTick++;
    if (p.orig.speed < 0x01c0 && this.#trailTick % 5 === 0) {
      this.#add(
        p.x + this.#rand(-6, 6),
        p.y + this.#rand(-4, 4),
        -p.vx * 0.4 + this.#rand(-12, 12),
        this.#rand(6, 22),
        0.45,
        5.5,
        '#333338',
        'SMOKE'
      );
    } else if (p.orig.speed > 0x0260 && this.#trailTick % 2 === 0) {
      this.#add(
        p.x - Math.cos(p.angle) * 18,
        p.y - Math.sin(p.angle) * 18,
        this.#rand(-8, 8),
        this.#rand(-8, 8),
        0.36,
        3.5,
        '#ffffff',
        'CONTRAIL'
      );
    }
  }

  emitCloudWake(x, y, vx, vy) {
    for (let i = 0; i < 5; i++) {
      this.#add(
        x + this.#rand(-16, 16),
        y + this.#rand(-10, 10),
        vx * 0.35 + this.#rand(-36, 36),
        vy * 0.35 + this.#rand(-24, 24),
        this.#rand(0.45, 0.78),
        this.#rand(9, 15),
        '#ffffff',
        'CLOUD_WAKE'
      );
    }
  }

  emitExplosion(x, y, color, heavy) {
    const count = heavy ? 22 : 14;
    this.#shakeIntensity = Math.max(this.#shakeIntensity, heavy ? 7.5 : 4.2);
    for (let i = 0; i < count; i++) {
      const ang = this.#rand(0, Math.PI * 2);
      const spd = this.#rand(35, heavy ? 240 : 175);
      const smoke = i % 3 === 0;
      this.#add(
        x,
        y,
        Math.cos(ang) * spd,
        Math.sin(ang) * spd + (smoke ? 24 : 40),
        smoke ? this.#rand(0.65, 1.15) : this.#rand(0.4, 0.88),
        smoke ? this.#rand(9, 16) : this.#rand(3.5, 6.5),
        smoke ? '#2e2929' : i % 2 === 0 ? color : '#ffc738',
        smoke ? 'SMOKE' : 'DEBRIS'
      );
    }
  }

  step(dt, theme, windNorm, reducedMotion = false) {
    const absW = Math.abs(windNorm);
    this.windsockPhase += dt * (1.6 + absW * 9.0 + (theme.id === 'STORM_FRONT' ? 2.5 : 0.0));

    if (!reducedMotion && this.#shakeIntensity > 0.1) {
      this.shakeX = this.#rand(-this.#shakeIntensity, this.#shakeIntensity);
      this.shakeY = this.#rand(-this.#shakeIntensity, this.#shakeIntensity);
      this.#shakeIntensity *= Math.pow(0.015, dt);
    } else {
      this.#shakeIntensity = 0;
      this.shakeX = 0;
      this.shakeY = 0;
    }

    if (theme.supportsLightning && !reducedMotion) {
      if (this.#lightningTimer > 0) {
        this.#lightningTimer = Math.max(0, this.#lightningTimer - dt);
        const prog = this.#lightningTimer / 0.36;
        this.lightningAlpha =
          prog > 0.72 || (prog > 0.3 && prog < 0.48) ? 0.55 * prog : 0.08 * prog;
      } else {
        this.lightningAlpha = 0;
        this.#lightningCooldown -= dt;
        if (this.#lightningCooldown <= 0) {
          this.#lightningTimer = 0.36;
          this.#lightningCooldown = this.#rand(4.8, 9.5);
        }
      }
    } else {
      this.lightningAlpha = 0;
      this.#lightningTimer = 0;
    }

    for (let i = this.particles.length - 1; i >= 0; i--) {
      const p = this.particles[i];
      p.age += dt;
      if (p.age >= p.life) {
        this.particles.splice(i, 1);
        continue;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      if (p.kind === 'DEBRIS' || p.kind === 'SPARK') p.vy -= 260 * dt;
      else if (p.kind === 'SMOKE' || p.kind === 'CLOUD_WAKE') {
        p.vx *= 0.96;
        p.vy *= 0.96;
        p.size += 12 * dt;
      }
    }

    for (let i = this.callouts.length - 1; i >= 0; i--) {
      const c = this.callouts[i];
      c.age += dt;
      if (c.age >= c.life) {
        this.callouts.splice(i, 1);
        continue;
      }
      c.y += 42 * dt;
    }
  }

  draw(ctx, xScale, runwayCenterY, altScale, groundAlt) {
    for (const p of this.particles) {
      const prog = p.age / Math.max(0.001, p.life);
      const baseAlpha =
        p.kind === 'SMOKE' ? 0.52 : p.kind === 'CLOUD_WAKE' ? 0.55 : p.kind === 'CONTRAIL' ? 0.65 : 0.85;
      const alpha = Math.max(0, Math.min(1, (1 - prog) * baseAlpha));
      const sx = p.x * xScale;
      const sy = runwayCenterY - (p.y - groundAlt) * altScale;
      const r = p.size * 0.5;
      ctx.fillStyle = `rgba(${p.rgb}, ${alpha.toFixed(3)})`;
      if (p.kind === 'DEBRIS') {
        ctx.fillRect(sx - r, sy - r, r * 2, r * 2);
      } else {
        ctx.beginPath();
        ctx.arc(sx, sy, r, 0, Math.PI * 2);
        ctx.fill();
      }
    }

    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    for (const c of this.callouts) {
      const prog = c.age / Math.max(0.001, c.life);
      const alpha = Math.max(0, Math.min(1, 1 - prog * prog));
      const sx = c.x * xScale;
      const sy = runwayCenterY - (c.y - groundAlt) * altScale;
      const px = c.text.includes('LIFE') ? 22 : 17;
      ctx.font = `bold ${px}px ui-monospace, SFMono-Regular, Menlo, monospace`;
      ctx.fillStyle = `rgba(0, 0, 0, ${alpha.toFixed(3)})`;
      ctx.fillText(c.text, sx + 1.5, sy + 1.5);
      ctx.fillStyle = `rgba(${c.rgb}, ${alpha.toFixed(3)})`;
      ctx.fillText(c.text, sx, sy);
    }
  }
}
