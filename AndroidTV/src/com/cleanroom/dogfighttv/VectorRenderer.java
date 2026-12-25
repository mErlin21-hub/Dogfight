package com.cleanroom.dogfighttv;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;

/** Crisp resolution-independent Android Canvas vector renderer matching Dogfight Arena v0.6.1. */
public final class VectorRenderer {
    public static final int[] PLAYER_PRIMARY = new int[] { 0xFF297AFA, 0xFFFF8F14, 0xFF2ECC3D, 0xFFAD4DF5 };
    private static final int[] PLAYER_HIGHLIGHT = new int[] { 0xFF7ABDFF, 0xFFFFCC5C, 0xFF85F585, 0xFFDB9EFF };
    private static final int[] PLAYER_SHADOW = new int[] { 0xFF143D9E, 0xFFA8470A, 0xFF12701C, 0xFF611F99 };
    private static final int[] PLAYER_STRIPE = new int[] { 0xFFF0F5FF, 0xFFFFF5D1, 0xFFF0FFE6, 0xFFFAE8FF };

    private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Path path = new Path();
    private final RectF rect = new RectF();

    public VectorRenderer() {
        fill.setStyle(Paint.Style.FILL);
        stroke.setStyle(Paint.Style.STROKE);
        stroke.setStrokeCap(Paint.Cap.ROUND);
        stroke.setStrokeJoin(Paint.Join.ROUND);
    }

    public void drawSky(Canvas c, float w, float h, float groundY, SkyTheme theme) {
        int[] bands = theme.skyBands;
        float bh = groundY / bands.length;
        for (int i = 0; i < bands.length; i++) {
            fill.setColor(bands[i]);
            c.drawRect(0, i * bh, w, (i + 1) * bh + 1.5f, fill);
        }
        int rng = 0x7A6E3B91;
        fill.setColor(Color.argb(theme.starAlpha, 255, 255, 255));
        for (int i = 0; i < theme.starCount; i++) {
            rng ^= (rng << 13);
            rng ^= (rng >>> 17);
            rng ^= (rng << 5);
            long u = rng & 0xFFFFFFFFL;
            float xf = (u % 336L) / 336.0f;
            int r = (int) ((u >>> 10) % 128L);
            int yRow = Math.min(58, Math.max(1, (0x400 / (r + 16)) - 6));
            float yf = yRow / 256.0f;
            c.drawRect(w * xf, h * yf, w * xf + 2.5f, h * yf + 2.5f, fill);
        }
    }

    public void drawTerrain(Canvas c, float w, float h, float groundY, SkyTheme theme,
                            FlightModelOriginal.ArenaMap map, double pulsePhase, double windNorm, double sockPhase) {
        switch (map) {
            case CANYON: {
                path.reset();
                path.moveTo(0, groundY);
                float maxH = h * (64f / 256f);
                for (float x = 0; x <= w + 24; x += 24) {
                    double n = x / w;
                    float ry = (float) (maxH * (0.48 + Math.sin(n * Math.PI * 4 + 0.4) * 0.24 + Math.cos(n * Math.PI * 9) * 0.14));
                    path.lineTo(x, groundY - ry);
                }
                path.lineTo(w, groundY);
                path.close();
                fill.setColor(0xD95C3024);
                c.drawPath(path, fill);
                fill.setColor(0xFFAD703D);
                c.drawRect(0, groundY, w, h, fill);
                fill.setColor(0xFFDBA35C);
                c.drawRect(0, groundY, w, groundY + 3, fill);
                break;
            }
            case CARRIER: {
                path.reset();
                path.moveTo(0, h);
                float waveBase = groundY - 14;
                for (float x = 0; x <= w + 18; x += 18) {
                    float wy = (float) (waveBase + Math.sin(x * 0.03 + pulsePhase * 1.8) * 4.0);
                    path.lineTo(x, wy);
                }
                path.lineTo(w, h);
                path.close();
                fill.setColor(0xFF0D427A);
                c.drawPath(path, fill);

                // Non-colliding background Carrier Control Island
                float ix = w * (150f / 336f);
                float iw = w * (36f / 336f);
                float ih = h * (38f / 238f);
                fill.setColor(0xB34D617A);
                c.drawRect(ix, groundY - ih, ix + iw, groundY, fill);
                stroke.setColor(0xC729384D); stroke.setStrokeWidth(2f);
                c.drawRect(ix, groundY - ih, ix + iw, groundY, stroke);
                float brTop = groundY - ih * 0.72f;
                fill.setColor(0xB87A8FA8);
                c.drawRect(ix - 12, brTop, ix + iw + 12, brTop + 16, fill);
                c.drawRect(ix - 12, brTop, ix + iw + 12, brTop + 16, stroke);
                fill.setColor(theme.litHangars ? 0xD9FFE05C : 0xA6388AC7);
                for (int j = 0; j < 5; j++) {
                    float wx = (ix - 6) + j * ((iw + 12 - 18) / 4f);
                    c.drawRect(wx, brTop + 5, wx + 8, brTop + 11, fill);
                }
                float mastX = ix + iw * 0.5f;
                float mastTop = groundY - ih - 26;
                stroke.setColor(0xC729384D); stroke.setStrokeWidth(2.5f);
                c.drawLine(mastX, groundY - ih, mastX, mastTop, stroke);
                float sweep = (float) (Math.abs(Math.cos(pulsePhase * 2.4)) * 28 + 5);
                fill.setColor(0xA6FFFFFF);
                c.drawRect(mastX - sweep * 0.5f, mastTop - 3, mastX + sweep * 0.5f, mastTop + 2, fill);
                drawWindsock(c, ix + iw * 0.2f, groundY - ih, windNorm, sockPhase);

                // Steel flight deck
                fill.setColor(0xFF3D454F);
                c.drawRect(0, groundY, w, h, fill);
                fill.setColor(0xFFE0B82E);
                c.drawRect(0, groundY, w, groundY + 3, fill);
                fill.setColor(0xA6FFFFFF);
                for (float dx = 24; dx < w - 24; dx += 66) {
                    c.drawRect(dx, groundY + 6, dx + 32, groundY + 9, fill);
                }
                break;
            }
            case AIRFIELD:
            default: {
                path.reset();
                path.moveTo(0, groundY);
                float maxH = h * (48f / 256f);
                for (float x = 0; x <= w + 20; x += 20) {
                    double n = x / w;
                    float ry = (float) (maxH * (0.60 + Math.sin(n * Math.PI * 5) * 0.25 + Math.sin(n * Math.PI * 11) * 0.12));
                    path.lineTo(x, groundY - ry);
                }
                path.lineTo(w, groundY);
                path.close();
                fill.setColor(theme.hillColor);
                c.drawPath(path, fill);
                fill.setColor(theme.groundColor);
                c.drawRect(0, groundY, w, h, fill);
                fill.setColor(theme.groundEdgeColor);
                c.drawRect(0, groundY, w, groundY + 3, fill);
                break;
            }
        }
    }

    public void drawObstacles(Canvas c, float w, float h, float groundY, SkyTheme theme,
                              FlightModelOriginal.ArenaMap map, double windNorm, double sockPhase) {
        if (map == FlightModelOriginal.ArenaMap.CARRIER) return;
        if (map == FlightModelOriginal.ArenaMap.CANYON) {
            float[][] specs = new float[][] {
                { 0f / 336f, 12f / 336f }, { 156f / 336f, 180f / 336f }, { 324f / 336f, 336f / 336f }
            };
            float hm = h * (22f / 238f);
            for (int i = 0; i < specs.length; i++) {
                float x = w * specs[i][0];
                float mw = w * (specs[i][1] - specs[i][0]);
                path.reset();
                path.moveTo(x - 3, groundY);
                path.lineTo(x + 1, groundY - hm);
                path.lineTo(x + mw * 0.28f, groundY - hm - 6);
                path.lineTo(x + mw * 0.72f, groundY - hm - 6);
                path.lineTo(x + mw - 1, groundY - hm);
                path.lineTo(x + mw + 3, groundY);
                path.close();
                fill.setColor(0xFF9E542E);
                c.drawPath(path, fill);
                fill.setColor(0xAD66331F);
                c.drawRect(x + 2, groundY - hm * 0.34f, x + mw - 2, groundY - hm * 0.34f + 5, fill);
                fill.setColor(0xB3CC804A);
                c.drawRect(x + 2, groundY - hm * 0.68f, x + mw - 2, groundY - hm * 0.68f + 5, fill);
                stroke.setColor(0xFF66331F); stroke.setStrokeWidth(2f);
                c.drawPath(path, stroke);
                if (i == 1) drawWindsock(c, x + mw * 0.5f, groundY - hm - 6, windNorm, sockPhase);
            }
            return;
        }

        // Classic Airfield hangars
        float[][] specs = new float[][] {
            { 0f / 336f, 16f / 336f }, { 152f / 336f, 184f / 336f }, { 320f / 336f, 336f / 336f }
        };
        float hh = h * (16f / 256f);
        int wallCol = theme == SkyTheme.NIGHT_PATROL ? 0xFF616B80
            : (theme == SkyTheme.SUNSET_ACE ? 0xFFDBB89E
            : (theme == SkyTheme.STORM_FRONT ? 0xFF9EA8B3 : 0xFFE6E3CF));
        int roofCol = theme == SkyTheme.NIGHT_PATROL ? 0xFF472414 : 0xFF8A3317;
        int doorCol = theme == SkyTheme.NIGHT_PATROL ? 0xFFFFC747
            : (theme == SkyTheme.SUNSET_ACE ? 0xFFEB943D : 0xFF471F0D);

        for (int i = 0; i < specs.length; i++) {
            float x = w * specs[i][0];
            float hw = w * (specs[i][1] - specs[i][0]);
            float wt = groundY - hh;
            float peak = wt - hh * 0.36f;

            fill.setColor(0x47000000);
            c.drawRect(x - 4, groundY - 2, x + hw + 4, groundY + 4, fill);
            fill.setColor(0xFF737570);
            c.drawRect(x - 1, groundY - 5, x + hw + 1, groundY, fill);
            fill.setColor(wallCol);
            c.drawRect(x, wt, x + hw, groundY - 5, fill);
            stroke.setColor(theme == SkyTheme.NIGHT_PATROL ? 0x47000000 : 0x24000000); stroke.setStrokeWidth(1.2f);
            for (float sx = x + 8; sx < x + hw - 4; sx += 9) {
                c.drawLine(sx, wt + 2, sx, groundY - 5, stroke);
            }

            path.reset();
            path.moveTo(x, wt + 1); path.lineTo(x + hw * 0.5f, peak + 2); path.lineTo(x + hw, wt + 1); path.close();
            fill.setColor(wallCol); c.drawPath(path, fill);

            path.reset();
            path.moveTo(x - 6, wt + 2); path.lineTo(x + hw * 0.5f, peak); path.lineTo(x + hw + 6, wt + 2); path.close();
            fill.setColor(roofCol); c.drawPath(path, fill);
            stroke.setColor(0x52000000); stroke.setStrokeWidth(2.2f);
            c.drawLine(x + hw * 0.5f, peak, x + hw + 6, wt + 2, stroke);
            stroke.setColor(theme == SkyTheme.NIGHT_PATROL ? 0x1AFFFFFF : 0x33FFFFFF); stroke.setStrokeWidth(1.6f);
            c.drawLine(x - 6, wt + 2, x + hw * 0.5f, peak, stroke);

            float dw = hw * 0.44f, dh = hh * 0.60f;
            float dx = x + (hw - dw) * 0.5f, dy = groundY - dh;
            fill.setColor(doorCol); c.drawRect(dx, dy, dx + dw, groundY, fill);
            stroke.setColor(0xFF382414); stroke.setStrokeWidth(1.8f);
            c.drawRect(dx, dy, dx + dw, groundY, stroke);
            c.drawLine(dx + dw * 0.5f, dy, dx + dw * 0.5f, groundY, stroke);

            if (i == 1) {
                fill.setColor(theme.litHangars ? 0xFFFFD961 : 0xBF5C94C7);
                float[] wxs = new float[] { x + hw * 0.10f, x + hw * 0.80f };
                for (float wx : wxs) {
                    c.drawRect(wx, wt + hh * 0.28f, wx + hw * 0.10f, wt + hh * 0.50f, fill);
                    stroke.setColor(0x80000000); stroke.setStrokeWidth(1.2f);
                    c.drawRect(wx, wt + hh * 0.28f, wx + hw * 0.10f, wt + hh * 0.50f, stroke);
                }
                drawWindsock(c, x + hw * 0.5f, peak, windNorm, sockPhase);
            }
        }
    }

    private void drawWindsock(Canvas c, float poleX, float baseY, double windNorm, double sockPhase) {
        float absW = (float) Math.abs(windNorm);
        float topY = baseY - 28;
        stroke.setColor(0xE6FFFFFF); stroke.setStrokeWidth(2.4f);
        c.drawLine(poleX, baseY + 1, poleX, topY, stroke);

        float dir = windNorm >= 0 ? 1f : -1f;
        float flutter = (float) (Math.sin(sockPhase) * (1.8 + absW * 4.2));
        float len = 12f + absW * 24f;
        float droop = 15f * (1f - Math.min(1f, absW * 1.15f));
        for (int s = 0; s < 4; s++) {
            float t0 = s / 4f, t1 = (s + 1) / 4f;
            float x0 = poleX + dir * len * t0, x1 = poleX + dir * len * t1;
            float d0 = (droop + flutter) * t0, d1 = (droop + flutter) * t1;
            float h0 = 7f - t0 * 3.2f, h1 = 7f - t1 * 3.2f;
            path.reset();
            path.moveTo(x0, topY + d0);
            path.lineTo(x1, topY + d1);
            path.lineTo(x1, topY + d1 + h1);
            path.lineTo(x0, topY + d0 + h0);
            path.close();
            fill.setColor(s % 2 == 0 ? 0xFFFF571F : 0xFFFFFFFF);
            c.drawPath(path, fill);
        }
    }

    public void drawPlane(Canvas c, float x, float y, double angle, int playerID,
                          float scale, boolean engineRunning, boolean teamPlay, double pulsePhase) {
        int idx = Math.abs(playerID) % 4;
        int outline = 0xFF12141A;
        int metal = 0xFFB8C2D1;
        int wood = 0xFF754D29;
        boolean facesRight = Math.cos(angle) >= 0;
        double upright = facesRight ? angle : (angle >= 0 ? angle - Math.PI : angle + Math.PI);
        int teamCol = CombatAndMatchModel.teamID(playerID) == 0 ? 0xFF8FF5FF : 0xFFFF523D;

        c.save();
        c.translate(x, y);
        c.rotate((float) Math.toDegrees(-upright));
        c.scale(facesRight ? scale : -scale, scale);

        // Undercarriage & wheel
        stroke.setColor(outline); stroke.setStrokeWidth(2.1f);
        c.drawLine(11, 5, 9, 15, stroke);
        c.drawLine(3, 5.5f, 9, 15, stroke);
        stroke.setColor(wood); stroke.setStrokeWidth(1.0f);
        c.drawLine(11, 5, 9, 15, stroke);
        c.drawLine(3, 5.5f, 9, 15, stroke);
        fill.setColor(0xFF1F2126); c.drawCircle(9, 15, 4.5f, fill);
        stroke.setColor(outline); stroke.setStrokeWidth(1.2f); c.drawCircle(9, 15, 4.5f, stroke);
        fill.setColor(PLAYER_STRIPE[idx]); c.drawCircle(9, 15, 2f, fill);

        // Tail skid
        stroke.setColor(outline); stroke.setStrokeWidth(1.6f);
        c.drawLine(-22, 3, -26, 8, stroke);

        // Rudder
        path.reset();
        path.moveTo(-20, -1); path.lineTo(-25.5f, -11.5f);
        path.quadTo(-30, -12, -31, -6);
        path.quadTo(-31.5f, 0, -28.5f, 1.5f);
        path.close();
        fill.setColor(PLAYER_PRIMARY[idx]); c.drawPath(path, fill);
        fill.setColor(teamPlay ? teamCol : PLAYER_STRIPE[idx]);
        c.drawRect(-30, -7.5f, -24, -4, fill);
        stroke.setColor(outline); stroke.setStrokeWidth(1.3f); c.drawPath(path, stroke);

        // Elevator
        rect.set(-29, -2, -18.5f, 1.6f);
        fill.setColor(PLAYER_SHADOW[idx]); c.drawRoundRect(rect, 1.8f, 1.8f, fill);
        stroke.setStrokeWidth(1.1f); c.drawRoundRect(rect, 1.8f, 1.8f, stroke);

        // Lower wing
        rect.set(-6.5f, 4, 14, 8.2f);
        fill.setColor(PLAYER_SHADOW[idx]); c.drawRoundRect(rect, 2, 2, fill);
        stroke.setStrokeWidth(1.3f); c.drawRoundRect(rect, 2, 2, stroke);

        // Fuselage
        path.reset();
        path.moveTo(24, -4.8f); path.lineTo(15, -6.4f); path.lineTo(4, -5.6f);
        path.lineTo(-26, -1.8f); path.lineTo(-26, 2.8f); path.lineTo(6, 6.2f);
        path.lineTo(22.5f, 5.2f); path.quadTo(26.5f, 0.2f, 24, -4.8f);
        path.close();
        fill.setColor(PLAYER_PRIMARY[idx]); c.drawPath(path, fill);
        stroke.setColor(PLAYER_HIGHLIGHT[idx]); stroke.setStrokeWidth(1.6f);
        c.drawLine(14, -5.4f, -24, -1.3f, stroke);
        fill.setColor(teamPlay ? teamCol : PLAYER_STRIPE[idx]);
        rect.set(-17, -1.2f, -4, 2.2f); c.drawRoundRect(rect, 1, 1, fill);

        // Engine cowl
        path.reset();
        path.moveTo(16.5f, -6.2f); path.lineTo(24, -4.8f);
        path.quadTo(26.5f, 0.2f, 22.5f, 5.2f); path.lineTo(16.5f, 5.6f); path.close();
        fill.setColor(metal); c.drawPath(path, fill);
        stroke.setColor(outline); stroke.setStrokeWidth(1.1f); c.drawPath(path, stroke);

        // Outer fuselage outline
        path.reset();
        path.moveTo(24, -4.8f); path.lineTo(15, -6.4f); path.lineTo(4, -5.6f);
        path.lineTo(-26, -1.8f); path.lineTo(-26, 2.8f); path.lineTo(6, 6.2f);
        path.lineTo(22.5f, 5.2f); path.quadTo(26.5f, 0.2f, 24, -4.8f);
        path.close();
        stroke.setColor(outline); stroke.setStrokeWidth(1.4f); c.drawPath(path, stroke);

        // Gun, cockpit, windscreen, helmet
        fill.setColor(0xFF292B33); c.drawRect(13, -7.6f, 24.5f, -5.8f, fill);
        fill.setColor(0xFF241C17); rect.set(-7.5f, -6.8f, 1, -3); c.drawRoundRect(rect, 1.5f, 1.5f, fill);
        stroke.setColor(0xD9FFFFFF); stroke.setStrokeWidth(1.3f); c.drawLine(1, -5.4f, -1.4f, -9, stroke);
        fill.setColor(wood); c.drawCircle(-3.1f, -6.9f, 2.5f, fill);
        stroke.setColor(outline); stroke.setStrokeWidth(1.0f); c.drawCircle(-3.1f, -6.9f, 2.5f, stroke);
        fill.setColor(0xFFE0F5FF); c.drawRect(-2.2f, -7.6f, -0.4f, -6.3f, fill);

        // Interplane struts
        float[] struts = new float[] { -1.5f, 10.5f };
        for (float sx : struts) {
            stroke.setColor(outline); stroke.setStrokeWidth(2.2f); c.drawLine(sx, -11, sx - 1.2f, 4.5f, stroke);
            stroke.setColor(wood); stroke.setStrokeWidth(1.1f); c.drawLine(sx, -11, sx - 1.2f, 4.5f, stroke);
        }

        // Upper wing
        rect.set(-4.5f, -14.8f, 18, -10.2f);
        fill.setColor(PLAYER_PRIMARY[idx]); c.drawRoundRect(rect, 2.2f, 2.2f, fill);
        rect.set(-3.2f, -14.2f, 16.3f, -12.7f);
        fill.setColor(PLAYER_HIGHLIGHT[idx]); c.drawRoundRect(rect, 0.8f, 0.8f, fill);
        if (teamPlay) {
            fill.setColor(teamCol); c.drawRect(10.5f, -14.4f, 15, -10.6f, fill);
        }
        rect.set(-4.5f, -14.8f, 18, -10.2f);
        stroke.setColor(outline); stroke.setStrokeWidth(1.35f); c.drawRoundRect(rect, 2.2f, 2.2f, stroke);

        // Spinner & propeller
        path.reset();
        path.moveTo(24, -3.2f); path.lineTo(29, 0); path.lineTo(24, 3.2f); path.close();
        fill.setColor(PLAYER_HIGHLIGHT[idx]); c.drawPath(path, fill);
        stroke.setColor(outline); stroke.setStrokeWidth(1.1f); c.drawPath(path, stroke);

        if (engineRunning) {
            float shimmer = (float) (0.76 + Math.abs(Math.sin(pulsePhase * 42.0 + playerID)) * 0.24);
            float dh = 22f * shimmer;
            rect.set(25.4f, -dh * 0.5f, 28.6f, dh * 0.5f);
            fill.setColor(0x99FFFFFF); c.drawOval(rect, fill);
            stroke.setColor(0xD9FFFFFF); stroke.setStrokeWidth(0.8f); c.drawOval(rect, stroke);
        } else {
            rect.set(25.8f, -10.5f, 28.2f, 10.5f);
            fill.setColor(0xFF241F1A); c.drawRoundRect(rect, 1, 1, fill);
            stroke.setColor(outline); stroke.setStrokeWidth(0.9f); c.drawRoundRect(rect, 1, 1, stroke);
        }
        c.restore();
    }

    public void drawBalloon(Canvas c, CombatAndMatchModel.Balloon b, float x, float y, float scale, double pulsePhase) {
        int outline = 0xFF14171F;
        float dir = b.vx >= 0 ? 1f : -1f;
        float sway = (float) Math.toDegrees(Math.sin(pulsePhase * 2.2 + b.id) * 0.04);

        c.save();
        c.translate(x, y);
        c.rotate(sway);
        c.scale(scale * dir, scale);

        if (b.isZeppelin) {
            rect.set(-54, -19, 54, 19);
            fill.setColor(0xFFBDC7D6);
            c.drawOval(rect, fill);
            fill.setColor(0xA6EBF2FA); c.drawOval(new RectF(-46, -15, 46, -1), fill);
            fill.setColor(0x996B758A); c.drawOval(new RectF(-46, 5, 46, 16), fill);
            stroke.setColor(0x5914171F); stroke.setStrokeWidth(1.1f);
            for (float rx : new float[] { -28, -10, 8, 26 }) {
                path.reset(); path.moveTo(rx, -17); path.quadTo(rx + 4, 0, rx, 17); c.drawPath(path, stroke);
            }
            fill.setColor(0xE6D6382E); c.drawRect(24, -14, 33, 14, fill);
            path.reset(); path.moveTo(-36, -14); path.lineTo(-54, -27); path.lineTo(-52, -8); path.close();
            fill.setColor(0xFF949EB3); c.drawPath(path, fill);
            stroke.setColor(outline); stroke.setStrokeWidth(1.2f); c.drawPath(path, stroke);
            path.reset(); path.moveTo(-36, 14); path.lineTo(-54, 26); path.lineTo(-52, 8); path.close();
            fill.setColor(0xFF808A9E); c.drawPath(path, fill);
            c.drawPath(path, stroke);
            rect.set(-54, -19, 54, 19); stroke.setStrokeWidth(1.6f); c.drawOval(rect, stroke);

            rect.set(-14, 19, 14, 28); fill.setColor(0xFF474D5C); c.drawRoundRect(rect, 3, 3, fill);
            stroke.setStrokeWidth(1.1f); c.drawRoundRect(rect, 3, 3, stroke);
            fill.setColor(0xFFFFE073);
            c.drawRect(-8, 22, -4.5f, 25, fill);
            c.drawRect(-1, 22, 2.5f, 25, fill);
            c.drawRect(6, 22, 9.5f, 25, fill);

            if (b.hp < b.maxHP) {
                float tw = b.maxHP * 10f - 3f;
                float sx = -tw * 0.5f;
                for (int i = 0; i < b.maxHP; i++) {
                    fill.setColor(i < b.hp ? 0xFFFAD129 : 0x73000000);
                    c.drawRect(sx + i * 10, 33, sx + i * 10 + 7, 37, fill);
                    stroke.setStrokeWidth(0.7f);
                    c.drawRect(sx + i * 10, 33, sx + i * 10 + 7, 37, stroke);
                }
            }
        } else {
            rect.set(-26, -16, 26, 16);
            fill.setColor(0xFFE03D2E); c.drawOval(rect, fill);
            c.save();
            path.reset(); path.addOval(rect, Path.Direction.CW); c.clipPath(path);
            fill.setColor(0xFFFAEBC2); c.drawRect(-8, -16, 8, 16, fill);
            fill.setColor(0x52FFFFFF); c.drawOval(new RectF(-18, -12, 18, -3), fill);
            c.restore();

            path.reset(); path.moveTo(-18, -12); path.lineTo(-31, -21); path.lineTo(-28, -6); path.close();
            fill.setColor(0xFFB82E24); c.drawPath(path, fill);
            stroke.setColor(outline); stroke.setStrokeWidth(1.1f); c.drawPath(path, stroke);
            path.reset(); path.moveTo(-18, 12); path.lineTo(-31, 20); path.lineTo(-28, 6); path.close();
            fill.setColor(0xFFB82E24); c.drawPath(path, fill);
            c.drawPath(path, stroke);

            rect.set(-26, -16, 26, 16); stroke.setStrokeWidth(1.5f); c.drawOval(rect, stroke);
            stroke.setColor(0xCC14171F); stroke.setStrokeWidth(1.0f);
            c.drawLine(-7, 14, -4, 25, stroke); c.drawLine(7, 14, 4, 25, stroke);
            rect.set(-6, 24, 6, 32); fill.setColor(0xFF996633); c.drawRoundRect(rect, 1.5f, 1.5f, fill);
            stroke.setColor(outline); stroke.setStrokeWidth(1.0f); c.drawRoundRect(rect, 1.5f, 1.5f, stroke);
        }
        c.restore();
    }

    public void drawExplosion(Canvas c, float x, float y, int counter, int heading, int playerColor) {
        int[] pal = new int[] { 0xFFFFEE00, 0xFFFF1100, 0xFF000000 };
        int idx = ((heading >> 3) + Math.max(0, counter)) % pal.length;
        int prim = pal[idx];
        int sec = pal[(idx + 1) % pal.length];
        float phase = Math.max(0, Math.min(4, counter)) / 4f;
        float r = 22 + (1 - phase) * 42;
        fill.setColor(Color.argb(175, Color.red(sec), Color.green(sec), Color.blue(sec)));
        c.drawCircle(x, y, r, fill);
        stroke.setColor(Color.argb(215, Color.red(playerColor), Color.green(playerColor), Color.blue(playerColor)));
        stroke.setStrokeWidth(3f);
        c.drawCircle(x, y, r, stroke);
        fill.setColor(Color.argb(235, Color.red(prim), Color.green(prim), Color.blue(prim)));
        c.drawCircle(x, y, Math.max(8, r * 0.44f), fill);
    }

    public void drawCloud(Canvas c, float cx, float cy, float cw, float ch, int color) {
        fill.setColor(color);
        float[][] blobs = new float[][] {
            { 0, 0, cw * 0.52f, ch },
            { -cw * 0.28f, ch * 0.18f, cw * 0.44f, ch * 0.80f },
            { cw * 0.27f, ch * 0.12f, cw * 0.46f, ch * 0.82f }
        };
        for (float[] bl : blobs) {
            rect.set(cx + bl[0] - bl[2], cy + bl[1] - bl[3] * 0.5f,
                     cx + bl[0] + bl[2], cy + bl[1] + bl[3] * 0.5f);
            c.drawOval(rect, fill);
        }
    }
}
