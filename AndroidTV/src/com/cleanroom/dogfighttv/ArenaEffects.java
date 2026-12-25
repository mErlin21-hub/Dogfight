package com.cleanroom.dogfighttv;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import java.util.ArrayList;
import java.util.List;

/** Particle system, floating callouts, windsock phase, lightning, and micro screen-shake. */
public final class ArenaEffects {
    enum Kind { SMOKE, CONTRAIL, SPARK, DEBRIS, CLOUD_WAKE, MUZZLE }

    static final class Particle {
        double x, y, vx, vy, age, life, size;
        int color;
        Kind kind;
    }

    static final class Callout {
        double x, y, age, life = 1.15;
        String text;
        int color;
    }

    public final List<Particle> particles = new ArrayList<>();
    public final List<Callout> callouts = new ArrayList<>();
    public final boolean[] cloudOccupancy = new boolean[4];
    public double shakeX = 0, shakeY = 0;
    public double lightningAlpha = 0;
    public double windsockPhase = 0;

    private double shakeIntensity = 0;
    private double lightningCooldown = 5.5;
    private double lightningTimer = 0;
    private int trailTick = 0;
    private long rng = 0xA2E4A5L;
    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint textPaint = new Paint(Paint.ANTI_ALIAS_FLAG);

    public ArenaEffects() {
        textPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD));
        textPaint.setTextAlign(Paint.Align.CENTER);
    }

    public void reset() {
        particles.clear();
        callouts.clear();
        for (int i = 0; i < 4; i++) cloudOccupancy[i] = false;
        shakeIntensity = 0; shakeX = 0; shakeY = 0;
        lightningAlpha = 0; lightningTimer = 0; lightningCooldown = 5.5;
        trailTick = 0;
    }

    public void emitCallout(double x, double y, String text, int color) {
        Callout c = new Callout();
        c.x = x; c.y = y + 18; c.text = text; c.color = color;
        callouts.add(c);
    }

    public void emitMuzzleFlash(double x, double y, double vx, double vy) {
        add(x, y, vx * 0.04, vy * 0.04, 0.09, 10, 0xFFFFF08C, Kind.MUZZLE);
        for (int i = 0; i < 2; i++) {
            add(x, y, rand(-60, 60) - vx * 0.06, rand(10, 75), rand(0.28, 0.45), 3, 0xFFFFCC40, Kind.SPARK);
        }
    }

    public void emitStallPuff(double x, double y, double vx) {
        for (int i = 0; i < 3; i++) {
            add(x + rand(-10, 10), y + rand(-8, 8), -vx * 0.25 + rand(-24, 24), rand(8, 38),
                rand(0.42, 0.72), rand(5, 9), 0xFF2B2B30, Kind.SMOKE);
        }
    }

    public void emitFlightTrails(CombatAndMatchModel.Plane p) {
        if (!p.isAlive || p.orig.mode != FlightModelOriginal.Mode.FLIGHT) return;
        trailTick++;
        if (p.orig.speed < 0x01C0 && trailTick % 5 == 0) {
            add(p.x + rand(-6, 6), p.y + rand(-4, 4), -p.vx * 0.4 + rand(-12, 12), rand(6, 22),
                0.45, 5.5, 0xFF333338, Kind.SMOKE);
        } else if (p.orig.speed > 0x0260 && trailTick % 2 == 0) {
            add(p.x - Math.cos(p.angle) * 18, p.y - Math.sin(p.angle) * 18,
                rand(-8, 8), rand(-8, 8), 0.36, 3.5, 0xA8FFFFFF, Kind.CONTRAIL);
        }
    }

    public void emitCloudWake(double x, double y, double vx, double vy) {
        for (int i = 0; i < 5; i++) {
            add(x + rand(-16, 16), y + rand(-10, 10), vx * 0.35 + rand(-36, 36), vy * 0.35 + rand(-24, 24),
                rand(0.45, 0.78), rand(9, 15), 0x8CFFFFFF, Kind.CLOUD_WAKE);
        }
    }

    public void emitExplosion(double x, double y, int color, boolean heavy) {
        int count = heavy ? 22 : 14;
        shakeIntensity = Math.max(shakeIntensity, heavy ? 7.5 : 4.2);
        for (int i = 0; i < count; i++) {
            double ang = rand(0, Math.PI * 2);
            double spd = rand(35, heavy ? 240 : 175);
            boolean smoke = (i % 3 == 0);
            add(x, y, Math.cos(ang) * spd, Math.sin(ang) * spd + (smoke ? 24 : 40),
                smoke ? rand(0.65, 1.15) : rand(0.40, 0.88),
                smoke ? rand(9, 16) : rand(3.5, 6.5),
                smoke ? 0xFF2E2929 : ((i % 2 == 0) ? color : 0xFFFFC738),
                smoke ? Kind.SMOKE : Kind.DEBRIS);
        }
    }

    public void step(double dt, SkyTheme theme, double windNorm) {
        double absW = Math.abs(windNorm);
        windsockPhase += dt * (1.6 + absW * 9.0 + (theme == SkyTheme.STORM_FRONT ? 2.5 : 0.0));

        if (shakeIntensity > 0.1) {
            shakeX = rand(-shakeIntensity, shakeIntensity);
            shakeY = rand(-shakeIntensity, shakeIntensity);
            shakeIntensity *= Math.pow(0.015, dt);
        } else {
            shakeIntensity = 0; shakeX = 0; shakeY = 0;
        }

        if (theme.supportsLightning) {
            if (lightningTimer > 0) {
                lightningTimer = Math.max(0, lightningTimer - dt);
                double prog = lightningTimer / 0.36;
                lightningAlpha = (prog > 0.72 || (prog > 0.30 && prog < 0.48)) ? 0.55 * prog : 0.08 * prog;
            } else {
                lightningAlpha = 0;
                lightningCooldown -= dt;
                if (lightningCooldown <= 0) {
                    lightningTimer = 0.36;
                    lightningCooldown = rand(4.8, 9.5);
                }
            }
        } else {
            lightningAlpha = 0; lightningTimer = 0;
        }

        for (int i = particles.size() - 1; i >= 0; i--) {
            Particle p = particles.get(i);
            p.age += dt;
            if (p.age >= p.life) { particles.remove(i); continue; }
            p.x += p.vx * dt;
            p.y += p.vy * dt;
            if (p.kind == Kind.DEBRIS || p.kind == Kind.SPARK) p.vy -= 260 * dt;
            else if (p.kind == Kind.SMOKE || p.kind == Kind.CLOUD_WAKE) {
                p.vx *= 0.96; p.vy *= 0.96; p.size += 12 * dt;
            }
        }
        for (int i = callouts.size() - 1; i >= 0; i--) {
            Callout c = callouts.get(i);
            c.age += dt;
            if (c.age >= c.life) { callouts.remove(i); continue; }
            c.y += 42 * dt;
        }
    }

    public void draw(Canvas canvas, double xScale, double runwayCenterY, double altScale, double groundAlt) {
        paint.setStyle(Paint.Style.FILL);
        for (Particle p : particles) {
            double prog = p.age / Math.max(0.001, p.life);
            int alpha = (int) Math.max(0, Math.min(255, (1.0 - prog) * (p.kind == Kind.SMOKE ? 132 : 218)));
            float sx = (float) (p.x * xScale);
            float sy = (float) (runwayCenterY - ((p.y - groundAlt) * altScale));
            float r = (float) (p.size * 0.5);
            paint.setColor(Color.argb(alpha, Color.red(p.color), Color.green(p.color), Color.blue(p.color)));
            if (p.kind == Kind.DEBRIS) canvas.drawRect(sx - r, sy - r, sx + r, sy + r, paint);
            else canvas.drawCircle(sx, sy, r, paint);
        }

        for (Callout c : callouts) {
            double prog = c.age / Math.max(0.001, c.life);
            int alpha = (int) Math.max(0, Math.min(255, (1.0 - prog * prog) * 255));
            float sx = (float) (c.x * xScale);
            float sy = (float) (runwayCenterY - ((c.y - groundAlt) * altScale));
            textPaint.setTextSize(c.text.contains("LIFE") ? 28f : 22f);
            textPaint.setColor(Color.argb(alpha, 0, 0, 0));
            canvas.drawText(c.text, sx + 2, sy + 2, textPaint);
            textPaint.setColor(Color.argb(alpha, Color.red(c.color), Color.green(c.color), Color.blue(c.color)));
            canvas.drawText(c.text, sx, sy, textPaint);
        }
    }

    private void add(double x, double y, double vx, double vy, double life, double size, int color, Kind kind) {
        if (particles.size() >= 220) particles.remove(0);
        Particle p = new Particle();
        p.x = x; p.y = y; p.vx = vx; p.vy = vy;
        p.life = life; p.size = size; p.color = color; p.kind = kind;
        particles.add(p);
    }

    private double rand(double lo, double hi) {
        rng = rng * 6364136223846793005L + 1L;
        double u = ((rng >>> 11) & ((1L << 53) - 1)) / (double) (1L << 53);
        return lo + (hi - lo) * u;
    }
}
