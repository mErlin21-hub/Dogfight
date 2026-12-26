/** Crisp resolution-independent HTML5 Canvas 2D vector renderer matching Dogfight Arena v0.7.0. */

import { teamID } from './combatModel.js';
import { ArenaMap } from './flightModel.js';

export const PLAYER_PRIMARY = ['#297afa', '#ff8f14', '#2ecc3d', '#ad4df5'];
const PLAYER_HIGHLIGHT = ['#7abdff', '#ffcc5c', '#85f585', '#db9eff'];
const PLAYER_SHADOW = ['#143d9e', '#a8470a', '#12701c', '#611f99'];
const PLAYER_STRIPE = ['#f0f5ff', '#fff5d1', '#f0ffe6', '#fae8ff'];

function hexToRgba(hex, a) {
  const n = parseInt(hex.slice(1), 16);
  return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${a})`;
}

function roundRectPath(ctx, x, y, w, h, r) {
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

export class VectorRenderer {
  drawSky(ctx, w, h, groundY, theme) {
    const bands = theme.skyBands;
    const bh = groundY / bands.length;
    for (let i = 0; i < bands.length; i++) {
      ctx.fillStyle = bands[i];
      ctx.fillRect(0, i * bh, w, bh + 1.5);
    }

    let rng = 0x7a6e3b91 | 0;
    ctx.fillStyle = `rgba(255, 255, 255, ${theme.starAlpha.toFixed(3)})`;
    for (let i = 0; i < theme.starCount; i++) {
      rng ^= rng << 13;
      rng ^= rng >>> 17;
      rng ^= rng << 5;
      const u = rng >>> 0;
      const xf = (u % 336) / 336.0;
      const r = (u >>> 10) % 128;
      const yRow = Math.min(58, Math.max(1, Math.trunc(0x400 / (r + 16)) - 6));
      const yf = yRow / 256.0;
      ctx.fillRect(w * xf, h * yf, 2, 2);
    }
  }

  drawTerrain(ctx, w, h, groundY, theme, map, pulsePhase, windNorm, sockPhase) {
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';

    if (map === ArenaMap.CANYON) {
      ctx.beginPath();
      ctx.moveTo(0, groundY);
      const maxH = h * (64 / 256);
      for (let x = 0; x <= w + 24; x += 24) {
        const n = x / w;
        const ry = maxH * (0.48 + Math.sin(n * Math.PI * 4 + 0.4) * 0.24 + Math.cos(n * Math.PI * 9) * 0.14);
        ctx.lineTo(x, groundY - ry);
      }
      ctx.lineTo(w, groundY);
      ctx.closePath();
      ctx.fillStyle = 'rgba(92, 48, 36, 0.85)';
      ctx.fill();
      ctx.fillStyle = '#ad703d';
      ctx.fillRect(0, groundY, w, h - groundY);
      ctx.fillStyle = '#dba35c';
      ctx.fillRect(0, groundY, w, 3);
      return;
    }

    if (map === ArenaMap.CARRIER) {
      ctx.beginPath();
      ctx.moveTo(0, h);
      const waveBase = groundY - 12;
      for (let x = 0; x <= w + 16; x += 16) {
        const wy = waveBase + Math.sin(x * 0.03 + pulsePhase * 1.8) * 3.5;
        ctx.lineTo(x, wy);
      }
      ctx.lineTo(w, h);
      ctx.closePath();
      ctx.fillStyle = '#0d427a';
      ctx.fill();

      // Non-colliding background Carrier Control Island
      const ix = w * (150 / 336);
      const iw = w * (36 / 336);
      const ih = h * (38 / 238);
      ctx.fillStyle = 'rgba(77, 97, 122, 0.7)';
      ctx.fillRect(ix, groundY - ih, iw, ih);
      ctx.strokeStyle = 'rgba(41, 56, 77, 0.78)';
      ctx.lineWidth = 1.8;
      ctx.strokeRect(ix, groundY - ih, iw, ih);

      const brTop = groundY - ih * 0.72;
      ctx.fillStyle = 'rgba(122, 143, 168, 0.72)';
      ctx.fillRect(ix - 10, brTop, iw + 20, 13);
      ctx.strokeRect(ix - 10, brTop, iw + 20, 13);

      ctx.fillStyle = theme.litHangars ? 'rgba(255, 224, 92, 0.85)' : 'rgba(56, 138, 199, 0.65)';
      for (let j = 0; j < 5; j++) {
        const wx = ix - 5 + j * ((iw + 10 - 14) / 4);
        ctx.fillRect(wx, brTop + 4, 6, 5);
      }

      const mastX = ix + iw * 0.5;
      const mastTop = groundY - ih - 22;
      ctx.strokeStyle = 'rgba(41, 56, 77, 0.78)';
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(mastX, groundY - ih);
      ctx.lineTo(mastX, mastTop);
      ctx.stroke();

      const sweep = Math.abs(Math.cos(pulsePhase * 2.4)) * 22 + 4;
      ctx.fillStyle = 'rgba(255, 255, 255, 0.65)';
      ctx.fillRect(mastX - sweep * 0.5, mastTop - 2.5, sweep, 4);
      this.drawWindsock(ctx, ix + iw * 0.2, groundY - ih, windNorm, sockPhase);

      // Steel flight deck
      ctx.fillStyle = '#3d454f';
      ctx.fillRect(0, groundY, w, h - groundY);
      ctx.fillStyle = '#e0b82e';
      ctx.fillRect(0, groundY, w, 3);
      ctx.fillStyle = 'rgba(255, 255, 255, 0.65)';
      for (let dx = 18; dx < w - 18; dx += 52) {
        ctx.fillRect(dx, groundY + 5, 24, 3);
      }
      return;
    }

    // Classic Airfield
    ctx.beginPath();
    ctx.moveTo(0, groundY);
    const maxH = h * (48 / 256);
    for (let x = 0; x <= w + 18; x += 18) {
      const n = x / w;
      const ry = maxH * (0.6 + Math.sin(n * Math.PI * 5) * 0.25 + Math.sin(n * Math.PI * 11) * 0.12);
      ctx.lineTo(x, groundY - ry);
    }
    ctx.lineTo(w, groundY);
    ctx.closePath();
    ctx.fillStyle = theme.hillColor;
    ctx.fill();
    ctx.fillStyle = theme.groundColor;
    ctx.fillRect(0, groundY, w, h - groundY);
    ctx.fillStyle = theme.groundEdgeColor;
    ctx.fillRect(0, groundY, w, 3);
  }

  drawObstacles(ctx, w, h, groundY, theme, map, windNorm, sockPhase) {
    if (map === ArenaMap.CARRIER) return;

    if (map === ArenaMap.CANYON) {
      const specs = [
        [0 / 336, 12 / 336],
        [156 / 336, 180 / 336],
        [324 / 336, 336 / 336],
      ];
      const hm = h * (22 / 238);
      for (let i = 0; i < specs.length; i++) {
        const x = w * specs[i][0];
        const mw = w * (specs[i][1] - specs[i][0]);
        ctx.beginPath();
        ctx.moveTo(x - 2, groundY);
        ctx.lineTo(x + 1, groundY - hm);
        ctx.lineTo(x + mw * 0.28, groundY - hm - 5);
        ctx.lineTo(x + mw * 0.72, groundY - hm - 5);
        ctx.lineTo(x + mw - 1, groundY - hm);
        ctx.lineTo(x + mw + 2, groundY);
        ctx.closePath();
        ctx.fillStyle = '#9e542e';
        ctx.fill();
        ctx.fillStyle = 'rgba(102, 51, 31, 0.68)';
        ctx.fillRect(x + 2, groundY - hm * 0.34, mw - 4, 4);
        ctx.fillStyle = 'rgba(204, 128, 74, 0.7)';
        ctx.fillRect(x + 2, groundY - hm * 0.68, mw - 4, 4);
        ctx.strokeStyle = '#66331f';
        ctx.lineWidth = 1.6;
        ctx.stroke();
        if (i === 1) this.drawWindsock(ctx, x + mw * 0.5, groundY - hm - 5, windNorm, sockPhase);
      }
      return;
    }

    // Classic Airfield hangars
    const specs = [
      [0 / 336, 16 / 336],
      [152 / 336, 184 / 336],
      [320 / 336, 336 / 336],
    ];
    const hh = h * (16 / 256);
    const wallCol =
      theme.id === 'NIGHT_PATROL'
        ? '#616b80'
        : theme.id === 'SUNSET_ACE'
          ? '#dbb89e'
          : theme.id === 'STORM_FRONT'
            ? '#9ea8b3'
            : '#e6e3cf';
    const roofCol = theme.id === 'NIGHT_PATROL' ? '#472414' : '#8a3317';
    const doorCol =
      theme.id === 'NIGHT_PATROL'
        ? '#ffc747'
        : theme.id === 'SUNSET_ACE'
          ? '#eb943d'
          : '#471f0d';

    for (let i = 0; i < specs.length; i++) {
      const x = w * specs[i][0];
      const hw = w * (specs[i][1] - specs[i][0]);
      const wt = groundY - hh;
      const peak = wt - hh * 0.36;

      ctx.fillStyle = 'rgba(0,0,0,0.28)';
      ctx.fillRect(x - 3, groundY - 2, hw + 6, 5);
      ctx.fillStyle = '#737570';
      ctx.fillRect(x - 1, groundY - 4, hw + 2, 4);
      ctx.fillStyle = wallCol;
      ctx.fillRect(x, wt, hw, groundY - 4 - wt);

      ctx.strokeStyle = theme.id === 'NIGHT_PATROL' ? 'rgba(0,0,0,0.28)' : 'rgba(0,0,0,0.14)';
      ctx.lineWidth = 1;
      for (let sx = x + 7; sx < x + hw - 3; sx += 7) {
        ctx.beginPath();
        ctx.moveTo(sx, wt + 2);
        ctx.lineTo(sx, groundY - 4);
        ctx.stroke();
      }

      ctx.beginPath();
      ctx.moveTo(x, wt + 1);
      ctx.lineTo(x + hw * 0.5, peak + 2);
      ctx.lineTo(x + hw, wt + 1);
      ctx.closePath();
      ctx.fillStyle = wallCol;
      ctx.fill();

      ctx.beginPath();
      ctx.moveTo(x - 5, wt + 2);
      ctx.lineTo(x + hw * 0.5, peak);
      ctx.lineTo(x + hw + 5, wt + 2);
      ctx.closePath();
      ctx.fillStyle = roofCol;
      ctx.fill();

      ctx.strokeStyle = 'rgba(0,0,0,0.32)';
      ctx.lineWidth = 1.8;
      ctx.beginPath();
      ctx.moveTo(x + hw * 0.5, peak);
      ctx.lineTo(x + hw + 5, wt + 2);
      ctx.stroke();

      ctx.strokeStyle =
        theme.id === 'NIGHT_PATROL' ? 'rgba(255,255,255,0.1)' : 'rgba(255,255,255,0.2)';
      ctx.lineWidth = 1.3;
      ctx.beginPath();
      ctx.moveTo(x - 5, wt + 2);
      ctx.lineTo(x + hw * 0.5, peak);
      ctx.stroke();

      const dw = hw * 0.44;
      const dh = hh * 0.6;
      const dx = x + (hw - dw) * 0.5;
      const dy = groundY - dh;
      ctx.fillStyle = doorCol;
      ctx.fillRect(dx, dy, dw, dh);
      ctx.strokeStyle = '#382414';
      ctx.lineWidth = 1.4;
      ctx.strokeRect(dx, dy, dw, dh);
      ctx.beginPath();
      ctx.moveTo(dx + dw * 0.5, dy);
      ctx.lineTo(dx + dw * 0.5, groundY);
      ctx.stroke();

      if (i === 1) {
        ctx.fillStyle = theme.litHangars ? '#ffd961' : 'rgba(92, 148, 199, 0.75)';
        for (const wx of [x + hw * 0.1, x + hw * 0.8]) {
          ctx.fillRect(wx, wt + hh * 0.28, hw * 0.1, hh * 0.22);
          ctx.strokeStyle = 'rgba(0,0,0,0.5)';
          ctx.lineWidth = 1;
          ctx.strokeRect(wx, wt + hh * 0.28, hw * 0.1, hh * 0.22);
        }
        this.drawWindsock(ctx, x + hw * 0.5, peak, windNorm, sockPhase);
      }
    }
  }

  drawWindsock(ctx, poleX, baseY, windNorm, sockPhase) {
    const absW = Math.abs(windNorm);
    const topY = baseY - 22;
    ctx.strokeStyle = 'rgba(255,255,255,0.9)';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(poleX, baseY + 1);
    ctx.lineTo(poleX, topY);
    ctx.stroke();

    const dir = windNorm >= 0 ? 1 : -1;
    const flutter = Math.sin(sockPhase) * (1.4 + absW * 3.4);
    const len = 10 + absW * 19;
    const droop = 12 * (1 - Math.min(1, absW * 1.15));
    for (let s = 0; s < 4; s++) {
      const t0 = s / 4;
      const t1 = (s + 1) / 4;
      const x0 = poleX + dir * len * t0;
      const x1 = poleX + dir * len * t1;
      const d0 = (droop + flutter) * t0;
      const d1 = (droop + flutter) * t1;
      const h0 = 5.6 - t0 * 2.6;
      const h1 = 5.6 - t1 * 2.6;
      ctx.beginPath();
      ctx.moveTo(x0, topY + d0);
      ctx.lineTo(x1, topY + d1);
      ctx.lineTo(x1, topY + d1 + h1);
      ctx.lineTo(x0, topY + d0 + h0);
      ctx.closePath();
      ctx.fillStyle = s % 2 === 0 ? '#ff571f' : '#ffffff';
      ctx.fill();
    }
  }

  drawPlane(ctx, x, y, angle, playerID, scale, engineRunning, teamPlay, pulsePhase) {
    const idx = Math.abs(playerID) % 4;
    const outline = '#12141a';
    const metal = '#b8c2d1';
    const wood = '#754d29';
    const facesRight = Math.cos(angle) >= 0;
    const upright = facesRight ? angle : angle >= 0 ? angle - Math.PI : angle + Math.PI;
    const teamCol = teamID(playerID) === 0 ? '#8ff5ff' : '#ff523d';

    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(-upright);
    ctx.scale(facesRight ? scale : -scale, scale);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';

    // Undercarriage & wheel
    ctx.strokeStyle = outline;
    ctx.lineWidth = 2.1;
    ctx.beginPath();
    ctx.moveTo(11, 5);
    ctx.lineTo(9, 15);
    ctx.moveTo(3, 5.5);
    ctx.lineTo(9, 15);
    ctx.stroke();

    ctx.strokeStyle = wood;
    ctx.lineWidth = 1.0;
    ctx.beginPath();
    ctx.moveTo(11, 5);
    ctx.lineTo(9, 15);
    ctx.moveTo(3, 5.5);
    ctx.lineTo(9, 15);
    ctx.stroke();

    ctx.fillStyle = '#1f2126';
    ctx.beginPath();
    ctx.arc(9, 15, 4.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.2;
    ctx.stroke();
    ctx.fillStyle = PLAYER_STRIPE[idx];
    ctx.beginPath();
    ctx.arc(9, 15, 2, 0, Math.PI * 2);
    ctx.fill();

    // Tail skid
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(-22, 3);
    ctx.lineTo(-26, 8);
    ctx.stroke();

    // Rudder
    ctx.beginPath();
    ctx.moveTo(-20, -1);
    ctx.lineTo(-25.5, -11.5);
    ctx.quadraticCurveTo(-30, -12, -31, -6);
    ctx.quadraticCurveTo(-31.5, 0, -28.5, 1.5);
    ctx.closePath();
    ctx.fillStyle = PLAYER_PRIMARY[idx];
    ctx.fill();
    ctx.fillStyle = teamPlay ? teamCol : PLAYER_STRIPE[idx];
    ctx.fillRect(-30, -7.5, 6, 3.5);
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.3;
    ctx.stroke();

    // Elevator
    roundRectPath(ctx, -29, -2, 10.5, 3.6, 1.8);
    ctx.fillStyle = PLAYER_SHADOW[idx];
    ctx.fill();
    ctx.lineWidth = 1.1;
    ctx.stroke();

    // Lower wing
    roundRectPath(ctx, -6.5, 4, 20.5, 4.2, 2);
    ctx.fillStyle = PLAYER_SHADOW[idx];
    ctx.fill();
    ctx.lineWidth = 1.3;
    ctx.stroke();

    // Fuselage
    const traceFuselage = () => {
      ctx.beginPath();
      ctx.moveTo(24, -4.8);
      ctx.lineTo(15, -6.4);
      ctx.lineTo(4, -5.6);
      ctx.lineTo(-26, -1.8);
      ctx.lineTo(-26, 2.8);
      ctx.lineTo(6, 6.2);
      ctx.lineTo(22.5, 5.2);
      ctx.quadraticCurveTo(26.5, 0.2, 24, -4.8);
      ctx.closePath();
    };
    traceFuselage();
    ctx.fillStyle = PLAYER_PRIMARY[idx];
    ctx.fill();

    ctx.strokeStyle = PLAYER_HIGHLIGHT[idx];
    ctx.lineWidth = 1.6;
    ctx.beginPath();
    ctx.moveTo(14, -5.4);
    ctx.lineTo(-24, -1.3);
    ctx.stroke();

    ctx.fillStyle = teamPlay ? teamCol : PLAYER_STRIPE[idx];
    roundRectPath(ctx, -17, -1.2, 13, 3.4, 1);
    ctx.fill();

    // Engine cowl
    ctx.beginPath();
    ctx.moveTo(16.5, -6.2);
    ctx.lineTo(24, -4.8);
    ctx.quadraticCurveTo(26.5, 0.2, 22.5, 5.2);
    ctx.lineTo(16.5, 5.6);
    ctx.closePath();
    ctx.fillStyle = metal;
    ctx.fill();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.1;
    ctx.stroke();

    traceFuselage();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.4;
    ctx.stroke();

    // Gun, cockpit, windscreen, pilot helmet
    ctx.fillStyle = '#292b33';
    ctx.fillRect(13, -7.6, 11.5, 1.8);
    ctx.fillStyle = '#241c17';
    roundRectPath(ctx, -7.5, -6.8, 8.5, 3.8, 1.5);
    ctx.fill();
    ctx.strokeStyle = 'rgba(255,255,255,0.85)';
    ctx.lineWidth = 1.3;
    ctx.beginPath();
    ctx.moveTo(1, -5.4);
    ctx.lineTo(-1.4, -9);
    ctx.stroke();
    ctx.fillStyle = wood;
    ctx.beginPath();
    ctx.arc(-3.1, -6.9, 2.5, 0, Math.PI * 2);
    ctx.fill();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.0;
    ctx.stroke();
    ctx.fillStyle = '#e0f5ff';
    ctx.fillRect(-2.2, -7.6, 1.8, 1.3);

    // Interplane struts
    for (const sx of [-1.5, 10.5]) {
      ctx.strokeStyle = outline;
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      ctx.moveTo(sx, -11);
      ctx.lineTo(sx - 1.2, 4.5);
      ctx.stroke();
      ctx.strokeStyle = wood;
      ctx.lineWidth = 1.1;
      ctx.stroke();
    }

    // Upper wing
    roundRectPath(ctx, -4.5, -14.8, 22.5, 4.6, 2.2);
    ctx.fillStyle = PLAYER_PRIMARY[idx];
    ctx.fill();
    roundRectPath(ctx, -3.2, -14.2, 19.5, 1.5, 0.8);
    ctx.fillStyle = PLAYER_HIGHLIGHT[idx];
    ctx.fill();
    if (teamPlay) {
      ctx.fillStyle = teamCol;
      ctx.fillRect(10.5, -14.4, 4.5, 3.8);
    }
    roundRectPath(ctx, -4.5, -14.8, 22.5, 4.6, 2.2);
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.35;
    ctx.stroke();

    // Spinner & propeller
    ctx.beginPath();
    ctx.moveTo(24, -3.2);
    ctx.lineTo(29, 0);
    ctx.lineTo(24, 3.2);
    ctx.closePath();
    ctx.fillStyle = PLAYER_HIGHLIGHT[idx];
    ctx.fill();
    ctx.strokeStyle = outline;
    ctx.lineWidth = 1.1;
    ctx.stroke();

    if (engineRunning) {
      const shimmer = 0.76 + Math.abs(Math.sin(pulsePhase * 42 + playerID)) * 0.24;
      const dh = 22 * shimmer;
      ctx.beginPath();
      ctx.ellipse(27, 0, 1.6, dh * 0.5, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(255,255,255,0.6)';
      ctx.fill();
      ctx.strokeStyle = 'rgba(255,255,255,0.85)';
      ctx.lineWidth = 0.8;
      ctx.stroke();
    } else {
      roundRectPath(ctx, 25.8, -10.5, 2.4, 21, 1);
      ctx.fillStyle = '#241f1a';
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 0.9;
      ctx.stroke();
    }

    ctx.restore();
  }

  drawBalloon(ctx, b, x, y, scale, pulsePhase) {
    const outline = '#14171f';
    const dir = b.vx >= 0 ? 1 : -1;
    const sway = Math.sin(pulsePhase * 2.2 + b.id) * 0.04;

    ctx.save();
    ctx.translate(x, y);
    ctx.rotate(sway);
    ctx.scale(scale * dir, scale);

    if (b.isZeppelin) {
      ctx.beginPath();
      ctx.ellipse(0, 0, 54, 19, 0, 0, Math.PI * 2);
      ctx.fillStyle = '#bdc7d6';
      ctx.fill();

      ctx.beginPath();
      ctx.ellipse(0, -8, 46, 7, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(235, 242, 250, 0.65)';
      ctx.fill();

      ctx.beginPath();
      ctx.ellipse(0, 10.5, 46, 5.5, 0, 0, Math.PI * 2);
      ctx.fillStyle = 'rgba(107, 117, 138, 0.6)';
      ctx.fill();

      ctx.strokeStyle = 'rgba(20, 23, 31, 0.35)';
      ctx.lineWidth = 1.1;
      for (const rx of [-28, -10, 8, 26]) {
        ctx.beginPath();
        ctx.moveTo(rx, -17);
        ctx.quadraticCurveTo(rx + 4, 0, rx, 17);
        ctx.stroke();
      }

      ctx.fillStyle = 'rgba(214, 56, 46, 0.9)';
      ctx.fillRect(24, -14, 9, 28);

      ctx.beginPath();
      ctx.moveTo(-36, -14);
      ctx.lineTo(-54, -27);
      ctx.lineTo(-52, -8);
      ctx.closePath();
      ctx.fillStyle = '#949eb3';
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 1.2;
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(-36, 14);
      ctx.lineTo(-54, 26);
      ctx.lineTo(-52, 8);
      ctx.closePath();
      ctx.fillStyle = '#808a9e';
      ctx.fill();
      ctx.stroke();

      ctx.beginPath();
      ctx.ellipse(0, 0, 54, 19, 0, 0, Math.PI * 2);
      ctx.strokeStyle = outline;
      ctx.lineWidth = 1.6;
      ctx.stroke();

      roundRectPath(ctx, -14, 19, 28, 9, 3);
      ctx.fillStyle = '#474d5c';
      ctx.fill();
      ctx.lineWidth = 1.1;
      ctx.stroke();

      ctx.fillStyle = '#ffe073';
      ctx.fillRect(-8, 22, 3.5, 3);
      ctx.fillRect(-1, 22, 3.5, 3);
      ctx.fillRect(6, 22, 3.5, 3);

      if (b.hp < b.maxHP) {
        const tw = b.maxHP * 10 - 3;
        const sx = -tw * 0.5;
        for (let i = 0; i < b.maxHP; i++) {
          ctx.fillStyle = i < b.hp ? '#fad129' : 'rgba(0,0,0,0.45)';
          ctx.fillRect(sx + i * 10, 33, 7, 4);
          ctx.lineWidth = 0.7;
          ctx.strokeStyle = outline;
          ctx.strokeRect(sx + i * 10, 33, 7, 4);
        }
      }
    } else {
      ctx.save();
      ctx.beginPath();
      ctx.ellipse(0, 0, 26, 16, 0, 0, Math.PI * 2);
      ctx.fillStyle = '#e03d2e';
      ctx.fill();
      ctx.clip();
      ctx.fillStyle = '#faebc2';
      ctx.fillRect(-8, -16, 16, 32);
      ctx.fillStyle = 'rgba(255,255,255,0.32)';
      ctx.beginPath();
      ctx.ellipse(0, -7.5, 18, 4.5, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();

      ctx.beginPath();
      ctx.moveTo(-18, -12);
      ctx.lineTo(-31, -21);
      ctx.lineTo(-28, -6);
      ctx.closePath();
      ctx.fillStyle = '#b82e24';
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 1.1;
      ctx.stroke();

      ctx.beginPath();
      ctx.moveTo(-18, 12);
      ctx.lineTo(-31, 20);
      ctx.lineTo(-28, 6);
      ctx.closePath();
      ctx.fillStyle = '#b82e24';
      ctx.fill();
      ctx.stroke();

      ctx.beginPath();
      ctx.ellipse(0, 0, 26, 16, 0, 0, Math.PI * 2);
      ctx.lineWidth = 1.5;
      ctx.stroke();

      ctx.strokeStyle = 'rgba(20,23,31,0.8)';
      ctx.lineWidth = 1.0;
      ctx.beginPath();
      ctx.moveTo(-7, 14);
      ctx.lineTo(-4, 25);
      ctx.moveTo(7, 14);
      ctx.lineTo(4, 25);
      ctx.stroke();

      roundRectPath(ctx, -6, 24, 12, 8, 1.5);
      ctx.fillStyle = '#996633';
      ctx.fill();
      ctx.strokeStyle = outline;
      ctx.lineWidth = 1.0;
      ctx.stroke();
    }
    ctx.restore();
  }

  drawExplosion(ctx, x, y, counter, heading, playerColor) {
    const pal = ['#ffee00', '#ff1100', '#000000'];
    const idx = ((heading >> 3) + Math.max(0, counter)) % pal.length;
    const prim = pal[idx];
    const sec = pal[(idx + 1) % pal.length];
    const phase = Math.max(0, Math.min(4, counter)) / 4;
    const r = 18 + (1 - phase) * 32;

    ctx.fillStyle = hexToRgba(sec, 0.69);
    ctx.beginPath();
    ctx.arc(x, y, r, 0, Math.PI * 2);
    ctx.fill();

    ctx.strokeStyle = hexToRgba(playerColor, 0.84);
    ctx.lineWidth = 2.5;
    ctx.stroke();

    ctx.fillStyle = hexToRgba(prim, 0.92);
    ctx.beginPath();
    ctx.arc(x, y, Math.max(6, r * 0.44), 0, Math.PI * 2);
    ctx.fill();
  }

  drawCloud(ctx, cx, cy, cw, ch, color) {
    ctx.fillStyle = color;
    const blobs = [
      [0, 0, cw * 0.52, ch * 0.5],
      [-cw * 0.28, ch * 0.18, cw * 0.44, ch * 0.4],
      [cw * 0.27, ch * 0.12, cw * 0.46, ch * 0.41],
    ];
    for (const bl of blobs) {
      ctx.beginPath();
      ctx.ellipse(cx + bl[0], cy + bl[1], bl[2], bl[3], 0, 0, Math.PI * 2);
      ctx.fill();
    }
  }
}
