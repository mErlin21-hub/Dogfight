package com.cleanroom.dogfighttv;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.SoundPool;
import java.util.EnumMap;
import java.util.Map;

/**
 * Low-latency Android TV SoundPool mixer reusing all 14 clean-room WAVs with stereo panning
 * and 4 distinct speed-pitched engine loops (0x27c - (speed >> 1)).
 */
public final class SoundEngine {
    public enum Event {
        SHOT, LAUNCH, RECOVERY, ENGINE_RESTART, CRASH, HANGAR_CLANG,
        MID_AIR_CRUNCH, LAST_LIFE, CUE, ENGINE_0, ENGINE_1, ENGINE_2, ENGINE_3
    }

    private final SoundPool pool;
    private final Map<Event, Integer> soundIds = new EnumMap<>(Event.class);
    private final int[] engineStreams = new int[4];
    private final float[] engineVolumes = new float[4];
    private final float[] detune = new float[] { 0.97f, 1.00f, 1.03f, 1.06f };
    private final Event[] engineEvents = new Event[] { Event.ENGINE_0, Event.ENGINE_1, Event.ENGINE_2, Event.ENGINE_3 };
    private volatile boolean muted = false;

    public SoundEngine(Context context) {
        AudioAttributes attrs = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build();
        pool = new SoundPool.Builder()
            .setMaxStreams(16)
            .setAudioAttributes(attrs)
            .build();

        load(context, Event.SHOT, R.raw.dfx_shot);
        load(context, Event.LAUNCH, R.raw.dfx_launch);
        load(context, Event.RECOVERY, R.raw.dfx_recovery);
        load(context, Event.ENGINE_RESTART, R.raw.dfx_engine_restart);
        load(context, Event.CRASH, R.raw.dfx_crash);
        load(context, Event.HANGAR_CLANG, R.raw.dfx_hangar_clang);
        load(context, Event.MID_AIR_CRUNCH, R.raw.dfx_midair_crunch);
        load(context, Event.LAST_LIFE, R.raw.dfx_last_life);
        load(context, Event.CUE, R.raw.dfx_cue);
        load(context, Event.ENGINE_0, R.raw.dfx_engine_0);
        load(context, Event.ENGINE_1, R.raw.dfx_engine_1);
        load(context, Event.ENGINE_2, R.raw.dfx_engine_2);
        load(context, Event.ENGINE_3, R.raw.dfx_engine_3);
    }

    private void load(Context ctx, Event ev, int resId) {
        try {
            soundIds.put(ev, pool.load(ctx, resId, 1));
        } catch (Throwable ignored) {
        }
    }

    public static float panForArenaX(double x) {
        double n = (x / 1920.0) * 2.0 - 1.0;
        return (float) (Math.max(-1.0, Math.min(1.0, n)) * 0.72);
    }

    public boolean isMuted() { return muted; }

    public void setMuted(boolean m) {
        muted = m;
        if (m) silenceEngines();
    }

    public void play(Event ev, float pan) {
        if (muted) return;
        Integer id = soundIds.get(ev);
        if (id == null || id == 0) return;
        float gain;
        switch (ev) {
            case CUE: gain = 0.50f; break;
            case ENGINE_RESTART: gain = 0.55f; break;
            case RECOVERY: gain = 0.58f; break;
            case HANGAR_CLANG: gain = 0.75f; break;
            case MID_AIR_CRUNCH: gain = 0.85f; break;
            case CRASH: gain = 0.75f; break;
            case SHOT: gain = 0.48f; break;
            default: gain = 0.55f; break;
        }
        float left = gain * Math.min(1f, 1f - Math.max(0f, pan));
        float right = gain * Math.min(1f, 1f + Math.min(0f, pan));
        pool.play(id, left, right, 1, 0, 1.0f);
    }

    public void updateEngines(CombatAndMatchModel model, boolean active) {
        int runningCount = 0;
        if (active && !muted) {
            for (CombatAndMatchModel.Plane p : model.planes) {
                if (isEngineRunning(p)) runningCount++;
            }
        }
        float baseGain = runningCount > 0 ? (float) (0.14 / Math.sqrt(runningCount)) : 0f;

        for (int i = 0; i < 4; i++) {
            CombatAndMatchModel.Plane p = i < model.planes.size() ? model.planes.get(i) : null;
            boolean run = active && !muted && p != null && isEngineRunning(p);
            float target = run ? baseGain : 0f;
            float cur = engineVolumes[i];
            float next = Math.abs(target - cur) < 0.004f ? target : cur + (target - cur) * (run ? 0.25f : 0.40f);
            engineVolumes[i] = next;

            if (next > 0.004f && p != null) {
                float pan = panForArenaX(p.x);
                float left = next * Math.min(1f, 1f - Math.max(0f, pan));
                float right = next * Math.min(1f, 1f + Math.min(0f, pan));
                double period = Math.max(200.0, 0x27C - (p.orig.speed >> 1));
                float rate = (float) Math.max(0.75, Math.min(2.0, (0x27C / period) * detune[i]));

                if (engineStreams[i] == 0) {
                    Integer id = soundIds.get(engineEvents[i]);
                    if (id != null && id != 0) {
                        engineStreams[i] = pool.play(id, left, right, 0, -1, rate);
                    }
                } else {
                    pool.setVolume(engineStreams[i], left, right);
                    pool.setRate(engineStreams[i], rate);
                }
            } else if (engineStreams[i] != 0) {
                pool.setVolume(engineStreams[i], 0f, 0f);
            }
        }
    }

    public void silenceEngines() {
        for (int i = 0; i < 4; i++) {
            engineVolumes[i] = 0f;
            if (engineStreams[i] != 0) {
                pool.setVolume(engineStreams[i], 0f, 0f);
            }
        }
    }

    public void pause() {
        silenceEngines();
        pool.autoPause();
    }

    public void resume() {
        pool.autoResume();
    }

    public void release() {
        silenceEngines();
        pool.release();
    }

    private boolean isEngineRunning(CombatAndMatchModel.Plane p) {
        return p.isAlive && (p.orig.mode == FlightModelOriginal.Mode.RUNWAY
            || p.orig.mode == FlightModelOriginal.Mode.FLIGHT);
    }
}
