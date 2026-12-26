package com.cleanroom.dogfighttv;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.InputDevice;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import java.util.List;

/**
 * Full-screen Google TV SurfaceView running exact 50 Hz fixed-step physics with smooth
 * display-rate frame interpolation, TV-remote + 4-gamepad lobby, overscan-safe HUD,
 * persistent preferences, and full v0.6.1 feature parity.
 */
public final class DogfightView extends SurfaceView implements SurfaceHolder.Callback, Runnable {
    public enum Screen { TITLE, LOBBY, PLAYING }

    public enum SeatKind {
        REMOTE, CONTROLLER, BOT_EASY, BOT_NORMAL, BOT_ACE, OUT;

        boolean isActive() { return this != OUT; }
        boolean isBot() { return this == BOT_EASY || this == BOT_NORMAL || this == BOT_ACE; }
        BotPilot.Difficulty difficulty() {
            if (this == BOT_EASY) return BotPilot.Difficulty.EASY;
            if (this == BOT_ACE) return BotPilot.Difficulty.ACE;
            return BotPilot.Difficulty.NORMAL;
        }
        String label(int padNumber) {
            switch (this) {
                case REMOTE: return "TV REMOTE";
                case CONTROLLER: return "GAMEPAD " + padNumber;
                case BOT_EASY: return "AI BOT · EASY";
                case BOT_NORMAL: return "AI BOT · NORMAL";
                case BOT_ACE: return "AI BOT · ACE";
                default: return "OUT TO LUNCH";
            }
        }
        String code() { return name(); }
        static SeatKind fromCode(String s, SeatKind fallback) {
            if (s == null) return fallback;
            try { return SeatKind.valueOf(s); } catch (IllegalArgumentException e) { return fallback; }
        }
    }

    private static final class Cloud {
        double x, y, speed, w, h;
        Cloud(double x, double y, double speed, double w, double h) {
            this.x = x; this.y = y; this.speed = speed; this.w = w; this.h = h;
        }
    }

    private static final double FIXED_STEP = 1.0 / 50.0;
    private static final String PREFS = "dogfight_tv_prefs";

    private Thread renderThread;
    private volatile boolean running = false;
    private final Object stateLock = new Object();
    private final java.util.concurrent.ConcurrentLinkedQueue<Runnable> pendingActions =
        new java.util.concurrent.ConcurrentLinkedQueue<>();

    private final SharedPreferences prefs;
    private final SoundEngine sound;
    private final VectorRenderer renderer = new VectorRenderer();
    private final ArenaEffects effects = new ArenaEffects();
    private final CombatAndMatchModel model = new CombatAndMatchModel();
    private final BotPilot botPilot = new BotPilot(System.nanoTime());

    private final Paint uiPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint uiStroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF uiRect = new RectF();

    public volatile Screen screen = Screen.TITLE;
    public volatile boolean paused = false;
    private volatile CombatAndMatchModel.MatchPhase currentPhase = CombatAndMatchModel.MatchPhase.WAITING;
    private volatile int[] seatPadIds = new int[] { -1, -1, -1, -1 };
    public SkyTheme skyTheme = SkyTheme.CLASSIC_COBALT;
    public FlightModelOriginal.ArenaMap arenaMap = FlightModelOriginal.ArenaMap.AIRFIELD;

    public final SeatKind[] seatKinds = new SeatKind[] {
        SeatKind.REMOTE, SeatKind.BOT_NORMAL, SeatKind.OUT, SeatKind.OUT
    };
    public final int[] seatDeviceIds = new int[] { -1, -1, -1, -1 };
    public final int[] sessionWins = new int[4];

    // Live inputs (written on UI thread by MainActivity, read on game thread)
    public volatile double remoteTurn = 0;
    public volatile boolean remoteAction = false;
    public final double[] deviceTurn = new double[4];
    public final boolean[] deviceAction = new boolean[4];

    // Lobby menu focus: 0..3 seats, 4 mode, 5 map, 6 balloons, 7 rules, 8 teams, 9 sky, 10 mute, 11 START
    public int lobbyFocus = 11;
    private final java.util.ArrayList<Integer> connectedPadIds = new java.util.ArrayList<>();

    private double simAcc = 0;
    private double pulsePhase = 0;
    private int simTick = 0;
    private CombatAndMatchModel.Plane[] prevPlanes;

    private final Cloud[] clouds = new Cloud[] {
        new Cloud(0.12, 0.34, 0.0028, 0.130, 0.072),
        new Cloud(0.39, 0.39, 0.0036, 0.150, 0.084),
        new Cloud(0.65, 0.31, 0.0023, 0.120, 0.068),
        new Cloud(0.86, 0.45, 0.0045, 0.140, 0.078),
        new Cloud(0.50, 0.49, 0.0031, 0.110, 0.064)
    };

    public DogfightView(Context context) {
        super(context);
        prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        sound = new SoundEngine(context);
        uiPaint.setTypeface(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD));
        uiStroke.setStyle(Paint.Style.STROKE);
        loadPrefs();
        model.resetMatch(arenaMap);
        currentPhase = model.phase;
        syncSeatActive();
        getHolder().addCallback(this);
        setFocusable(true);
        setFocusableInTouchMode(true);
    }

    private void loadPrefs() {
        try { model.victoryMode = CombatAndMatchModel.VictoryMode.valueOf(prefs.getString("mode", "LIVES_ELIMINATION")); }
        catch (Exception ignored) {}
        try { model.arenaTwist = CombatAndMatchModel.ArenaTwist.valueOf(prefs.getString("twist", "STANDARD")); }
        catch (Exception ignored) {}
        try { arenaMap = FlightModelOriginal.ArenaMap.valueOf(prefs.getString("map", "AIRFIELD")); }
        catch (Exception ignored) {}
        try { skyTheme = SkyTheme.valueOf(prefs.getString("sky", "CLASSIC_COBALT")); }
        catch (Exception ignored) {}
        model.balloonsEnabled = prefs.getBoolean("balloons", false);
        model.teamPlay = prefs.getBoolean("teams", false);
        sound.setMuted(prefs.getBoolean("muted", false));

        for (int i = 0; i < 4; i++) {
            SeatKind def = (i == 0) ? SeatKind.REMOTE : (i == 1 ? SeatKind.BOT_NORMAL : SeatKind.OUT);
            SeatKind k = SeatKind.fromCode(prefs.getString("seat_" + i, null), def);
            if (k == SeatKind.CONTROLLER) k = def;
            seatKinds[i] = k;
        }
        syncSeatActive();
    }

    private void savePrefs() {
        SharedPreferences.Editor e = prefs.edit();
        e.putString("mode", model.victoryMode.name());
        e.putString("twist", model.arenaTwist.name());
        e.putString("map", arenaMap.name());
        e.putString("sky", skyTheme.name());
        e.putBoolean("balloons", model.balloonsEnabled);
        e.putBoolean("teams", model.teamPlay);
        e.putBoolean("muted", sound.isMuted());
        for (int i = 0; i < 4; i++) {
            if (seatKinds[i] != SeatKind.CONTROLLER) e.putString("seat_" + i, seatKinds[i].code());
        }
        e.apply();
    }

    private void postAction(Runnable r) {
        pendingActions.offer(r);
    }

    private void publishSeatPadIds() {
        int[] snap = new int[4];
        for (int i = 0; i < 4; i++) {
            snap[i] = (seatKinds[i] == SeatKind.CONTROLLER) ? seatDeviceIds[i] : -1;
        }
        seatPadIds = snap;
    }

    private void syncSeatActive() {
        for (int i = 0; i < 4; i++) {
            model.seatActive[i] = seatKinds[i].isActive();
        }
        publishSeatPadIds();
    }

    public boolean isInActiveFlight() {
        return screen == Screen.PLAYING && !paused && currentPhase == CombatAndMatchModel.MatchPhase.RUNNING;
    }

    public int padSlotNumber(int deviceId) {
        int idx = connectedPadIds.indexOf(deviceId);
        return idx >= 0 ? (idx + 1) : 1;
    }

    private void clearControllerSeat(int seatIndex) {
        seatDeviceIds[seatIndex] = -1;
        deviceTurn[seatIndex] = 0;
        deviceAction[seatIndex] = false;
        boolean remoteTaken = false;
        for (int j = 0; j < 4; j++) {
            if (j != seatIndex && seatKinds[j] == SeatKind.REMOTE) {
                remoteTaken = true;
                break;
            }
        }
        seatKinds[seatIndex] = (seatIndex == 0 && !remoteTaken) ? SeatKind.REMOTE : SeatKind.OUT;
    }

    public void setConnectedPads(int[] deviceIds) {
        final int[] copy = deviceIds != null ? deviceIds.clone() : new int[0];
        if (renderThread == null) {
            synchronized (stateLock) {
                applyConnectedPads(copy);
            }
        } else {
            postAction(() -> applyConnectedPads(copy));
        }
    }

    private void applyConnectedPads(int[] deviceIds) {
        connectedPadIds.clear();
        for (int id : deviceIds) {
            if (!connectedPadIds.contains(id)) connectedPadIds.add(id);
        }
        for (int i = 0; i < 4; i++) {
            if (seatKinds[i] == SeatKind.CONTROLLER && !connectedPadIds.contains(seatDeviceIds[i])) {
                clearControllerSeat(i);
            }
        }
        if (screen != Screen.PLAYING && !connectedPadIds.isEmpty()) {
            boolean anyController = false;
            for (int i = 0; i < 4; i++) {
                if (seatKinds[i] == SeatKind.CONTROLLER) {
                    anyController = true;
                    break;
                }
            }
            if (!anyController && seatKinds[0] == SeatKind.REMOTE) {
                seatKinds[0] = SeatKind.CONTROLLER;
                seatDeviceIds[0] = connectedPadIds.get(0);
            }
        }
        syncSeatActive();
    }

    public int seatForDevice(int deviceId) {
        int[] snap = seatPadIds;
        for (int i = 0; i < 4; i++) {
            if (snap[i] == deviceId) return i;
        }
        return -1;
    }

    public void onDeviceDisconnected(int deviceId) {
        postAction(() -> applyDeviceDisconnected(deviceId));
    }

    private void applyDeviceDisconnected(int deviceId) {
        connectedPadIds.remove(Integer.valueOf(deviceId));
        for (int i = 0; i < 4; i++) {
            if (seatKinds[i] == SeatKind.CONTROLLER && seatDeviceIds[i] == deviceId) {
                clearControllerSeat(i);
            }
        }
        syncSeatActive();
    }

    /** Assigns an unassigned gamepad to P1/REMOTE, open seat, or bot slot when confirming from title/lobby. */
    public boolean joinController(int deviceId) {
        postAction(() -> applyJoinController(deviceId));
        return true;
    }

    private void applyJoinController(int deviceId) {
        if (!connectedPadIds.contains(deviceId)) connectedPadIds.add(deviceId);
        boolean fromTitle = (screen == Screen.TITLE);
        if (fromTitle) {
            screen = Screen.LOBBY;
        }
        if (screen != Screen.LOBBY) return;
        if (seatForDevice(deviceId) >= 0) {
            if (fromTitle) {
                sound.play(SoundEngine.Event.CUE, 0);
            }
            return;
        }

        int target = -1;
        for (int i = 0; i < 4; i++) {
            if (seatKinds[i] == SeatKind.REMOTE) { target = i; break; }
        }
        if (target < 0) {
            for (int i = 0; i < 4; i++) {
                if (seatKinds[i] == SeatKind.OUT) { target = i; break; }
            }
        }
        if (target < 0) {
            for (int i = 0; i < 4; i++) {
                if (seatKinds[i].isBot()) { target = i; break; }
            }
        }
        if (target < 0) target = 0;

        seatKinds[target] = SeatKind.CONTROLLER;
        seatDeviceIds[target] = deviceId;
        syncSeatActive();
        sound.play(fromTitle ? SoundEngine.Event.CUE : SoundEngine.Event.LAUNCH,
            fromTitle ? 0 : SoundEngine.panForArenaX(target * 480.0 + 240.0));
    }

    public void onLobbyMove(int dy) {
        postAction(() -> lobbyFocus = (lobbyFocus + dy + 12) % 12);
    }

    public void onLobbyActivate() {
        postAction(this::applyLobbyActivate);
    }

    private void applyLobbyActivate() {
        if (screen == Screen.TITLE) {
            screen = Screen.LOBBY;
            sound.play(SoundEngine.Event.CUE, 0);
            return;
        }
        if (screen == Screen.PLAYING) {
            if (model.phase == CombatAndMatchModel.MatchPhase.FINISHED) returnToLobby();
            return;
        }
        if (lobbyFocus >= 0 && lobbyFocus < 4) {
            cycleSeat(lobbyFocus, 1);
        } else if (lobbyFocus == 4) {
            model.victoryMode = model.victoryMode.next(); savePrefs();
        } else if (lobbyFocus == 5) {
            arenaMap = arenaMap.next(); savePrefs();
        } else if (lobbyFocus == 6) {
            model.balloonsEnabled = !model.balloonsEnabled; savePrefs();
        } else if (lobbyFocus == 7) {
            model.arenaTwist = model.arenaTwist.next(); savePrefs();
        } else if (lobbyFocus == 8) {
            model.teamPlay = !model.teamPlay; savePrefs();
        } else if (lobbyFocus == 9) {
            skyTheme = skyTheme.next(); savePrefs();
        } else if (lobbyFocus == 10) {
            sound.setMuted(!sound.isMuted()); savePrefs();
        } else if (lobbyFocus == 11) {
            startMatch();
        }
    }

    public void onLobbyCycleSide(int dir) {
        postAction(() -> applyLobbyCycleSide(dir));
    }

    private void applyLobbyCycleSide(int dir) {
        if (screen != Screen.LOBBY) return;
        if (lobbyFocus >= 0 && lobbyFocus < 4) cycleSeat(lobbyFocus, dir);
        else applyLobbyActivate();
    }

    public void onStartOrPause() {
        postAction(this::applyStartOrPause);
    }

    private void applyStartOrPause() {
        if (screen == Screen.TITLE) {
            screen = Screen.LOBBY;
            sound.play(SoundEngine.Event.CUE, 0);
        } else if (screen == Screen.LOBBY) {
            startMatch();
        } else if (model.phase == CombatAndMatchModel.MatchPhase.RUNNING) {
            paused = !paused;
            if (paused) sound.silenceEngines();
        } else if (model.phase == CombatAndMatchModel.MatchPhase.FINISHED) {
            returnToLobby();
        }
    }

    public boolean onFinishedConfirm() {
        if (screen == Screen.PLAYING && currentPhase == CombatAndMatchModel.MatchPhase.FINISHED) {
            postAction(this::returnToLobby);
            return true;
        }
        return false;
    }

    public boolean onBack() {
        if (screen == Screen.PLAYING) {
            postAction(this::applyBackFromPlaying);
            return true;
        }
        if (screen == Screen.LOBBY) {
            postAction(() -> {
                if (screen == Screen.LOBBY) screen = Screen.TITLE;
            });
            return true;
        }
        return false;
    }

    private void applyBackFromPlaying() {
        if (screen != Screen.PLAYING) return;
        if (model.phase == CombatAndMatchModel.MatchPhase.RUNNING && !paused) {
            paused = true;
            sound.silenceEngines();
            return;
        }
        returnToLobby();
    }

    public boolean canStart() {
        int active = 0;
        boolean t0 = false, t1 = false;
        for (int i = 0; i < 4; i++) {
            if (seatKinds[i].isActive()) {
                active++;
                if (CombatAndMatchModel.teamID(i) == 0) t0 = true;
                else t1 = true;
            }
        }
        return model.teamPlay ? (t0 && t1) : (active >= 2);
    }

    private void cycleSeat(int id, int dir) {
        java.util.ArrayList<int[]> options = new java.util.ArrayList<>();
        // Connected gamepads not already assigned to another seat
        for (int padId : connectedPadIds) {
            boolean takenByOther = false;
            for (int j = 0; j < 4; j++) {
                if (j != id && seatKinds[j] == SeatKind.CONTROLLER && seatDeviceIds[j] == padId) {
                    takenByOther = true;
                    break;
                }
            }
            if (!takenByOther) options.add(new int[] { SeatKind.CONTROLLER.ordinal(), padId });
        }
        boolean remoteTaken = false;
        for (int j = 0; j < 4; j++) {
            if (j != id && seatKinds[j] == SeatKind.REMOTE) {
                remoteTaken = true;
                break;
            }
        }
        if (!remoteTaken) options.add(new int[] { SeatKind.REMOTE.ordinal(), -1 });
        options.add(new int[] { SeatKind.BOT_EASY.ordinal(), -1 });
        options.add(new int[] { SeatKind.BOT_NORMAL.ordinal(), -1 });
        options.add(new int[] { SeatKind.BOT_ACE.ordinal(), -1 });
        options.add(new int[] { SeatKind.OUT.ordinal(), -1 });

        int curKind = seatKinds[id].ordinal();
        int curDev = (seatKinds[id] == SeatKind.CONTROLLER) ? seatDeviceIds[id] : -1;
        int curIdx = -1;
        for (int k = 0; k < options.size(); k++) {
            if (options.get(k)[0] == curKind && options.get(k)[1] == curDev) {
                curIdx = k;
                break;
            }
        }
        int step = (dir >= 0) ? 1 : -1;
        int nextIdx = (curIdx < 0) ? 0 : (curIdx + step + options.size()) % options.size();
        int[] chosen = options.get(nextIdx);
        seatKinds[id] = SeatKind.values()[chosen[0]];
        seatDeviceIds[id] = chosen[1];
        deviceTurn[id] = 0;
        deviceAction[id] = false;
        syncSeatActive();
        savePrefs();
    }

    private void startMatch() {
        if (!canStart()) return;
        syncSeatActive();
        effects.reset();
        botPilot.reset(System.nanoTime());
        simTick = 0;
        simAcc = 0;
        paused = false;
        model.startMatch(arenaMap);
        currentPhase = model.phase;
        prevPlanes = model.snapshotPlanes();
        screen = Screen.PLAYING;
        sound.play(SoundEngine.Event.CUE, 0);
    }

    private void returnToLobby() {
        sound.silenceEngines();
        effects.reset();
        paused = false;
        simAcc = 0;
        model.resetMatch(arenaMap);
        currentPhase = model.phase;
        prevPlanes = null;
        screen = Screen.LOBBY;
    }

    public void onActivityPause() {
        running = false;
        sound.pause();
        if (renderThread != null) {
            try { renderThread.join(400); } catch (InterruptedException ignored) {}
            renderThread = null;
        }
    }

    public void onActivityResume() {
        sound.resume();
        if (getHolder().getSurface().isValid() && !running) {
            running = true;
            renderThread = new Thread(this, "DogfightLoop");
            renderThread.start();
        }
    }

    public void onActivityDestroy() {
        onActivityPause();
        sound.release();
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        if (!running) {
            running = true;
            renderThread = new Thread(this, "DogfightLoop");
            renderThread.start();
        }
    }

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {}

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        running = false;
        if (renderThread != null) {
            try { renderThread.join(400); } catch (InterruptedException ignored) {}
            renderThread = null;
        }
    }

    @Override
    public void run() {
        long lastNs = System.nanoTime();
        while (running) {
            long nowNs = System.nanoTime();
            double dt = Math.min(0.1, Math.max(0.0, (nowNs - lastNs) / 1_000_000_000.0));
            lastNs = nowNs;

            Runnable cmd;
            while ((cmd = pendingActions.poll()) != null) {
                cmd.run();
            }

            stepFrame(dt);

            Canvas canvas = null;
            try {
                canvas = getHolder().lockHardwareCanvas();
            } catch (Throwable ignored) {
                canvas = getHolder().lockCanvas();
            }
            if (canvas != null) {
                try {
                    drawFrame(canvas);
                } finally {
                    getHolder().unlockCanvasAndPost(canvas);
                }
            }

            long frameMs = (System.nanoTime() - nowNs) / 1_000_000L;
            long sleepMs = Math.max(2L, 16L - frameMs);
            try { Thread.sleep(sleepMs); } catch (InterruptedException ignored) {}
        }
    }

    private void stepFrame(double dt) {
        if (paused) {
            sound.silenceEngines();
            return;
        }

        double windNorm = currentWindNorm();
        double cloudSpeedMult = skyTheme.cloudSpeedMult;
        double baseDir = (model.arenaTwist == CombatAndMatchModel.ArenaTwist.DYNAMIC_WIND) ? (windNorm * 3.8) : -1.0;
        for (Cloud cl : clouds) {
            cl.x += cl.speed * cloudSpeedMult * baseDir * dt;
            if (cl.x < -0.15) cl.x += 1.30;
            if (cl.x > 1.15) cl.x -= 1.30;
        }
        pulsePhase += dt;
        effects.step(dt, skyTheme, windNorm);

        if (screen == Screen.PLAYING && model.phase == CombatAndMatchModel.MatchPhase.RUNNING) {
            simAcc += dt;
            int steps = 0;
            while (simAcc >= FIXED_STEP && steps < 6) {
                stepSimulation();
                simAcc -= FIXED_STEP;
                steps++;
            }
            if (steps == 6) simAcc = 0;
        } else {
            simAcc = 0;
        }

        sound.updateEngines(model, screen == Screen.PLAYING && model.phase == CombatAndMatchModel.MatchPhase.RUNNING && !paused);
    }

    private void stepSimulation() {
        simTick++;
        CombatAndMatchModel.Input[] inputs = new CombatAndMatchModel.Input[4];
        for (int i = 0; i < 4; i++) {
            switch (seatKinds[i]) {
                case REMOTE:
                    inputs[i] = new CombatAndMatchModel.Input(remoteTurn, remoteAction);
                    break;
                case CONTROLLER:
                    inputs[i] = new CombatAndMatchModel.Input(deviceTurn[i], deviceAction[i]);
                    break;
                case BOT_EASY:
                case BOT_NORMAL:
                case BOT_ACE:
                    inputs[i] = botPilot.decide(i, model, seatKinds[i].difficulty(), simTick);
                    break;
                default:
                    inputs[i] = CombatAndMatchModel.Input.NONE;
                    break;
            }
        }

        CombatAndMatchModel.Plane[] before = model.snapshotPlanes();
        prevPlanes = before;
        CombatAndMatchModel.StepResult res = model.step(inputs, FIXED_STEP);
        currentPhase = model.phase;

        // Effects & audio
        for (int i = 0; i < Math.min(2, res.newBullets.size()); i++) {
            CombatAndMatchModel.Bullet b = res.newBullets.get(i);
            effects.emitMuzzleFlash(b.x, b.y, b.vx, b.vy);
            sound.play(SoundEngine.Event.SHOT, SoundEngine.panForArenaX(b.x));
        }
        if (!res.hits.isEmpty()) {
            boolean allMutual = true;
            for (CombatAndMatchModel.Hit h : res.hits) {
                if (model.planes.get(h.shooterID).score > before[h.shooterID].score) {
                    allMutual = false; break;
                }
            }
            float pan = SoundEngine.panForArenaX(model.planes.get(res.hits.get(0).targetID).x);
            sound.play(allMutual ? SoundEngine.Event.MID_AIR_CRUNCH : SoundEngine.Event.CRASH, pan);
        }

        for (CombatAndMatchModel.Plane p : model.planes) {
            CombatAndMatchModel.Plane prev = before[p.playerID];
            float pan = SoundEngine.panForArenaX(p.x);
            if (prev.orig.mode == FlightModelOriginal.Mode.PRELAUNCH && p.orig.mode == FlightModelOriginal.Mode.RUNWAY) {
                sound.play(SoundEngine.Event.LAUNCH, pan);
            }
            if (prev.phase != CombatAndMatchModel.PlanePhase.RECOVERY && p.phase == CombatAndMatchModel.PlanePhase.RECOVERY) {
                model.stats.get(p.playerID).stalls++;
                effects.emitStallPuff(p.x, p.y, p.vx);
                sound.play(SoundEngine.Event.RECOVERY, pan);
            }
            if (prev.phase == CombatAndMatchModel.PlanePhase.RECOVERY && p.phase == CombatAndMatchModel.PlanePhase.FLYING) {
                sound.play(SoundEngine.Event.ENGINE_RESTART, pan);
            }
            if (prev.phase != CombatAndMatchModel.PlanePhase.DEAD && p.phase == CombatAndMatchModel.PlanePhase.DEAD) {
                if (res.hits.isEmpty()) {
                    model.stats.get(p.playerID).environmentCrashes++;
                    boolean hitObs = model.origModel.overlapsObstacle(prev.orig);
                    sound.play(hitObs ? SoundEngine.Event.HANGAR_CLANG : SoundEngine.Event.CRASH, pan);
                }
                effects.emitExplosion(p.x, p.y, VectorRenderer.PLAYER_PRIMARY[p.playerID], res.hits.size() >= 2);
            }
            if (model.victoryMode == CombatAndMatchModel.VictoryMode.LIVES_ELIMINATION
                    && model.arenaTwist != CombatAndMatchModel.ArenaTwist.SUDDEN_DEATH
                    && prev.livesRemaining > 1 && p.livesRemaining == 1) {
                sound.play(SoundEngine.Event.LAST_LIFE, pan);
            }
            effects.emitFlightTrails(p);

            boolean wasCloud = effects.cloudOccupancy[p.playerID];
            boolean inCloud = p.isAlive && (p.phase == CombatAndMatchModel.PlanePhase.FLYING
                || p.phase == CombatAndMatchModel.PlanePhase.RECOVERY) && isInsideCloud(p.x, p.y);
            effects.cloudOccupancy[p.playerID] = inCloud;
            if (wasCloud && !inCloud && p.isAlive) {
                effects.emitCloudWake(p.x, p.y, p.vx, p.vy);
            }
        }

        for (CombatAndMatchModel.BalloonPop pop : res.balloonPops) {
            effects.emitExplosion(pop.x, pop.y, pop.isZeppelin ? 0xFFD9E0F0 : 0xFFEB472E, pop.isZeppelin);
            sound.play(pop.isZeppelin ? SoundEngine.Event.MID_AIR_CRUNCH : SoundEngine.Event.CRASH, SoundEngine.panForArenaX(pop.x));
            if (pop.shooterID != null && pop.points > 0) {
                effects.emitCallout(pop.x, pop.y, pop.isZeppelin ? ("+" + pop.points + " ZEP") : ("+" + pop.points),
                    pop.isZeppelin ? 0xFFFFE04C : 0xFFFFFFFF);
            }
        }
        for (double[] hp : res.balloonArmorHits) {
            effects.emitMuzzleFlash(hp[0], hp[1], 0, 80);
            sound.play(SoundEngine.Event.HANGAR_CLANG, SoundEngine.panForArenaX(hp[0]));
        }
        for (int pid : res.extraLivesAwarded) {
            CombatAndMatchModel.Plane p = model.planes.get(pid);
            effects.emitCallout(p.x, p.y, "+1 LIFE!", 0xFF75FF59);
            sound.play(SoundEngine.Event.ENGINE_RESTART, SoundEngine.panForArenaX(p.x));
        }

        if (res.finished) {
            if (model.winnerTeamID != null) {
                for (int i = 0; i < 4; i++) {
                    if (model.seatActive[i] && CombatAndMatchModel.teamID(i) == model.winnerTeamID) {
                        sessionWins[i]++;
                    }
                }
            } else if (model.winnerPlayerID != null) {
                sessionWins[model.winnerPlayerID]++;
            }
            sound.silenceEngines();
            if (model.winnerPlayerID != null || model.winnerTeamID != null) {
                sound.play(SoundEngine.Event.CUE, 0);
            }
        }
    }

    private double currentWindNorm() {
        if (model.arenaTwist != CombatAndMatchModel.ArenaTwist.DYNAMIC_WIND) return -0.25;
        return Math.max(-1.0, Math.min(1.0, model.currentWindFixedPerTick / 110.0));
    }

    private String windReadout() {
        if (model.arenaTwist != CombatAndMatchModel.ArenaTwist.DYNAMIC_WIND) return null;
        double w = currentWindNorm();
        double aw = Math.abs(w);
        if (aw < 0.14) return "CALM";
        int n = aw > 0.68 ? 3 : (aw > 0.36 ? 2 : 1);
        String g = w < 0 ? "◀" : "▶";
        StringBuilder sb = new StringBuilder("WIND ");
        for (int i = 0; i < n; i++) sb.append(g);
        return sb.toString();
    }

    private boolean isInsideCloud(double x, double y) {
        double nx = x / 1920.0;
        double ny = 0.88 - ((y - 90.0) / 900.0) * 0.81;
        for (Cloud cl : clouds) {
            if (Math.abs(nx - cl.x) <= cl.w * 0.62 && Math.abs(ny - cl.y) <= cl.h * 0.60) return true;
        }
        return false;
    }

    private void drawFrame(Canvas c) {
        float w = c.getWidth();
        float h = c.getHeight();
        float footerH = Math.max(76f, h * 0.088f);
        float arenaH = h - footerH;
        float groundY = arenaH - 6f;

        if (screen == Screen.TITLE) {
            drawTitleScreen(c, w, h);
            return;
        }

        double windNorm = currentWindNorm();
        c.save();
        c.translate((float) effects.shakeX, (float) effects.shakeY);

        renderer.drawSky(c, w, arenaH, groundY, skyTheme);
        if (effects.lightningAlpha > 0.01) {
            uiPaint.setColor(Color.argb((int) (effects.lightningAlpha * 115), 255, 255, 255));
            c.drawRect(0, 0, w, arenaH, uiPaint);
        }
        renderer.drawTerrain(c, w, arenaH, groundY, skyTheme, arenaMap, pulsePhase, windNorm, effects.windsockPhase);
        renderer.drawObstacles(c, w, arenaH, groundY, skyTheme, arenaMap, windNorm, effects.windsockPhase);

        double xScale = w / 1920.0;
        double spriteW = Math.max(56.0, w * (19.0 / 336.0));
        double spriteH = spriteW * (54.0 / 68.0);
        double runwayCenterY = groundY - Math.max(15.0, spriteH * 0.28);
        double ceilingY = arenaH * (16.0 / 238.0);
        double altScale = (runwayCenterY - ceilingY) / 900.0;
        double alpha = (model.phase == CombatAndMatchModel.MatchPhase.RUNNING)
            ? Math.max(0.0, Math.min(1.0, simAcc / FIXED_STEP)) : 1.0;

        effects.draw(c, xScale, runwayCenterY, altScale, 90.0);

        // Balloons & Zeppelins (interpolated)
        float bScale = Math.max(0.9f, w / 1200f);
        for (CombatAndMatchModel.Balloon b : model.balloons) {
            if (!b.isAlive) continue;
            double bx = b.x - b.vx * ((1.0 - alpha) * FIXED_STEP);
            if (bx < 0) bx += 1920.0;
            if (bx > 1920.0) bx -= 1920.0;
            float sx = (float) (bx * xScale);
            float sy = (float) (runwayCenterY - ((b.y - 90.0) * altScale));
            renderer.drawBalloon(c, b, sx, sy, bScale, pulsePhase);
        }

        // Planes (interpolated)
        float pScale = (float) Math.max(0.85, spriteW / 64.0);
        for (CombatAndMatchModel.Plane p : model.planes) {
            double rx = p.x, ry = p.y, ra = p.angle;
            if (p.isAlive && prevPlanes != null && prevPlanes[p.playerID] != null && prevPlanes[p.playerID].isAlive) {
                CombatAndMatchModel.Plane prev = prevPlanes[p.playerID];
                if (prev.phase == p.phase || (prev.phase != CombatAndMatchModel.PlanePhase.RUNWAY && p.phase != CombatAndMatchModel.PlanePhase.RUNWAY)) {
                    double dx = p.x - prev.x;
                    if (dx > 960.0) dx -= 1920.0;
                    if (dx < -960.0) dx += 1920.0;
                    rx = prev.x + dx * alpha;
                    if (rx < 0) rx += 1920.0;
                    if (rx > 1920.0) rx -= 1920.0;
                    ry = prev.y + (p.y - prev.y) * alpha;
                    double da = p.angle - prev.angle;
                    while (da <= -Math.PI) da += Math.PI * 2;
                    while (da > Math.PI) da -= Math.PI * 2;
                    if (Math.abs(da) <= 0.65) ra = prev.angle + da * alpha;
                }
            }
            float sx = (float) (rx * xScale);
            float sy = (float) (runwayCenterY - ((ry - 90.0) * altScale));
            if (p.isAlive) {
                boolean eng = p.orig.mode == FlightModelOriginal.Mode.RUNWAY || p.orig.mode == FlightModelOriginal.Mode.FLIGHT;
                renderer.drawPlane(c, sx, sy, ra, p.playerID, pScale, eng, model.teamPlay, pulsePhase);
            } else if (p.orig.mode == FlightModelOriginal.Mode.EXPLODING) {
                renderer.drawExplosion(c, sx, sy, p.orig.counter, p.orig.heading, VectorRenderer.PLAYER_PRIMARY[p.playerID]);
            }
        }

        // Bullets (interpolated)
        for (CombatAndMatchModel.Bullet b : model.bullets) {
            double bx = b.x, by = b.y;
            if (b.age >= FIXED_STEP) {
                double back = (1.0 - alpha) * FIXED_STEP;
                bx -= b.vx * back;
                by -= b.vy * back;
            }
            float sx = (float) (bx * xScale);
            float sy = (float) (runwayCenterY - ((by - 90.0) * altScale));
            float tLen = skyTheme.brightTracers ? 28f : 18f;
            float sgnX = b.vx >= 0 ? 1f : -1f;
            float sgnY = b.vy >= 0 ? 1f : -1f;
            uiStroke.setColor(skyTheme.brightTracers ? 0xFFFFF5A6 : 0xD9FFFFFF);
            uiStroke.setStrokeWidth(skyTheme.brightTracers ? 3.5f : 2.5f);
            c.drawLine(sx - sgnX * tLen, sy + sgnY * 5f, sx, sy, uiStroke);
            uiPaint.setColor(0xFFFFE66B);
            c.drawCircle(sx, sy, 3.2f, uiPaint);
        }

        // Dynamic Wind streaks
        if (model.arenaTwist == CombatAndMatchModel.ArenaTwist.DYNAMIC_WIND) {
            double aw = Math.abs(windNorm);
            if (aw > 0.14) {
                float sLen = (float) (18 + aw * 36);
                float dir = windNorm < 0 ? -1f : 1f;
                uiStroke.setColor(Color.argb((int) ((0.08 + aw * 0.22) * 255), 255, 255, 255));
                uiStroke.setStrokeWidth(2f);
                for (int i = 0; i < 12; i++) {
                    double spd = (0.14 + aw * 0.42) * (0.8 + (i % 4) * 0.12);
                    double rawX = (i * 0.17 + pulsePhase * (windNorm < 0 ? -spd : spd)) % 1.0;
                    if (rawX < 0) rawX += 1.0;
                    float sx = (float) (w * rawX);
                    float sy = (float) (arenaH * (0.10 + ((i * 19) % 66) / 100.0));
                    c.drawLine(sx - dir * sLen, sy, sx, sy, uiStroke);
                }
            }
        }

        // Occluding clouds
        for (Cloud cl : clouds) {
            renderer.drawCloud(c, (float) (w * cl.x), (float) (arenaH * cl.y),
                (float) (w * cl.w), (float) (arenaH * cl.h), skyTheme.cloudColor);
        }

        // Storm lightning plane silhouettes inside clouds
        if (effects.lightningAlpha > 0.28) {
            uiPaint.setColor(Color.argb((int) (effects.lightningAlpha * 184), 0, 0, 0));
            for (CombatAndMatchModel.Plane p : model.planes) {
                if (p.isAlive && effects.cloudOccupancy[p.playerID]) {
                    float sx = (float) (p.x * xScale);
                    float sy = (float) (runwayCenterY - ((p.y - 90.0) * altScale));
                    uiRect.set(sx - (float) spriteW * 0.34f, sy - (float) spriteH * 0.16f,
                               sx + (float) spriteW * 0.34f, sy + (float) spriteH * 0.16f);
                    c.drawOval(uiRect, uiPaint);
                }
            }
        }
        c.restore();

        // Footer score/lives bar (matches ground theme color)
        uiPaint.setColor(arenaMap == FlightModelOriginal.ArenaMap.CARRIER ? 0xFF3D454F
            : (arenaMap == FlightModelOriginal.ArenaMap.CANYON ? 0xFFAD703D : skyTheme.groundColor));
        c.drawRect(0, arenaH, w, h, uiPaint);
        drawFooterCounters(c, w, arenaH, footerH);

        // Overscan-safe top-right live status pill (wind + timer + mute)
        if (screen == Screen.PLAYING) {
            drawStatusPill(c, w, h);
        }

        if (screen == Screen.LOBBY) {
            drawLobbyOverlay(c, w, h);
        } else if (paused) {
            drawPauseOverlay(c, w, h);
        } else if (model.phase == CombatAndMatchModel.MatchPhase.FINISHED) {
            drawGameOverOverlay(c, w, h);
        }
    }

    private void drawTitleScreen(Canvas c, float w, float h) {
        float groundY = h * (226f / 256f);
        renderer.drawSky(c, w, h, groundY, skyTheme);
        renderer.drawTerrain(c, w, h, groundY, skyTheme, arenaMap, pulsePhase, -0.25, effects.windsockPhase);
        renderer.drawObstacles(c, w, h, groundY, skyTheme, arenaMap, -0.25, effects.windsockPhase);

        uiPaint.setTextAlign(Paint.Align.CENTER);
        uiPaint.setColor(0xFF3DFF0D); uiPaint.setTextSize(h * 0.105f);
        c.drawText("DOGFIGHT ARENA", w * 0.5f, h * 0.34f, uiPaint);
        uiPaint.setTextSize(h * 0.048f);
        c.drawText("CLASSIC BIPLANE COMBAT", w * 0.5f, h * 0.43f, uiPaint);

        uiPaint.setColor(0xFFFFFF00); uiPaint.setTextSize(h * 0.030f);
        c.drawText("INSPIRED BY DOGFIGHT SIMULATOR V1.2B", w * 0.5f, h * 0.54f, uiPaint);
        uiPaint.setColor(0xFFFF8F0A); uiPaint.setTextSize(h * 0.036f);
        c.drawText("ORIGINAL GAME BY DAN RHODES - 1994", w * 0.5f, h * 0.60f, uiPaint);
        uiPaint.setColor(0xFFFFFFFF); uiPaint.setTextSize(h * 0.025f);
        c.drawText("GOOGLE TV EDITION", w * 0.5f, h * 0.65f, uiPaint);

        if (Math.sin(pulsePhase * 4.5) > -0.3) {
            uiPaint.setColor(0xFFFFFF00); uiPaint.setTextSize(h * 0.042f);
            c.drawText("PRESS OK OR CONTROLLER X / A", w * 0.5f, h * 0.77f, uiPaint);
        }
    }

    private void drawStatusPill(Canvas c, float w, float h) {
        String label = paused ? "PAUSED"
            : (model.victoryMode == CombatAndMatchModel.VictoryMode.TIME_LIMIT
                ? String.format("%02d:%02d", ((int) Math.ceil(model.timeRemaining)) / 60, ((int) Math.ceil(model.timeRemaining)) % 60)
                : "");
        String wind = windReadout();
        String mute = sound.isMuted() ? "MUTED" : "";
        StringBuilder sb = new StringBuilder();
        if (wind != null) sb.append(wind);
        if (!label.isEmpty()) { if (sb.length() > 0) sb.append("  ·  "); sb.append(label); }
        if (!mute.isEmpty()) { if (sb.length() > 0) sb.append("  ·  "); sb.append(mute); }
        if (sb.length() == 0) return;

        float marginX = w * 0.04f, marginY = h * 0.04f;
        uiPaint.setTextSize(22f);
        float tw = uiPaint.measureText(sb.toString());
        uiRect.set(w - marginX - tw - 28, marginY, w - marginX, marginY + 38);
        uiPaint.setColor(0x99000000);
        c.drawRoundRect(uiRect, 8, 8, uiPaint);
        uiPaint.setColor(0xFFFFFFFF);
        uiPaint.setTextAlign(Paint.Align.CENTER);
        c.drawText(sb.toString(), uiRect.centerX(), uiRect.centerY() + 8, uiPaint);
    }

    private void drawFooterCounters(Canvas c, float w, float arenaH, float footerH) {
        float[] fracs = new float[] { 0.095f, 0.381f, 0.619f, 0.905f };
        boolean pulse = ((Math.sin(pulsePhase * 8.0) + 1.0) * 0.5) > 0.5;
        uiPaint.setTextAlign(Paint.Align.CENTER);

        for (int i = 0; i < 4; i++) {
            CombatAndMatchModel.Plane p = model.planes.get(i);
            boolean active = seatKinds[i].isActive();
            int val = (model.victoryMode == CombatAndMatchModel.VictoryMode.LIVES_ELIMINATION)
                ? p.livesRemaining : p.score;
            float cx = w * fracs[i];
            float cy = arenaH + footerH * 0.50f;
            boolean lastLife = active && model.victoryMode == CombatAndMatchModel.VictoryMode.LIVES_ELIMINATION
                && model.arenaTwist != CombatAndMatchModel.ArenaTwist.SUDDEN_DEATH && val == 1;

            uiPaint.setTextSize(footerH * 0.56f);
            uiPaint.setColor(lastLife ? (pulse ? 0xFFFF381F : 0xFFFFFF00) : (active ? 0xFFFFFFFF : 0x48FFFFFF));
            c.drawText(String.valueOf(val), cx, cy + footerH * 0.08f, uiPaint);

            int pcol = VectorRenderer.PLAYER_PRIMARY[i];
            uiPaint.setColor(active ? pcol : Color.argb(60, Color.red(pcol), Color.green(pcol), Color.blue(pcol)));
            c.drawRect(cx - 34, cy + footerH * 0.16f, cx + 34, cy + footerH * 0.22f, uiPaint);

            if (active && model.balloonsEnabled) {
                for (int k = 0; k < 5; k++) {
                    uiPaint.setColor(k < p.balloonPoints ? 0xFFFFFF00 : 0x55000000);
                    c.drawCircle(cx - 18 + k * 9, cy + footerH * 0.30f, 3.2f, uiPaint);
                }
            } else if (active && (seatKinds[i].isBot() || model.teamPlay)) {
                String tag = (model.teamPlay ? ("T" + (CombatAndMatchModel.teamID(i) + 1)) : "");
                if (seatKinds[i].isBot()) tag = tag.isEmpty() ? seatKinds[i].difficulty().shortTag : (tag + "·" + seatKinds[i].difficulty().shortTag);
                uiPaint.setColor(0xD9FFFFFF);
                uiPaint.setTextSize(15f);
                c.drawText(tag, cx, cy + footerH * 0.38f, uiPaint);
            }
        }
    }

    private void drawLobbyOverlay(Canvas c, float w, float h) {
        float pw = Math.min(w * 0.62f, 820f);
        float ph = Math.min(h * 0.80f, 700f);
        float left = (w - pw) * 0.5f, top = (h - ph) * 0.5f - 16f;
        uiRect.set(left, top, left + pw, top + ph);
        uiPaint.setColor(0xDC05070E);
        c.drawRoundRect(uiRect, 14, 14, uiPaint);
        uiStroke.setColor(0xC0FFFFFF); uiStroke.setStrokeWidth(3f);
        c.drawRoundRect(uiRect, 14, 14, uiStroke);

        uiPaint.setTextAlign(Paint.Align.LEFT);
        uiPaint.setColor(0xFFFFFF00); uiPaint.setTextSize(34f);
        c.drawText("PILOT ASSIGNMENT", left + 36, top + 52, uiPaint);

        uiPaint.setTextAlign(Paint.Align.RIGHT);
        String hint = !connectedPadIds.isEmpty()
            ? (connectedPadIds.size() + " GAMEPAD" + (connectedPadIds.size() == 1 ? "" : "S") + " READY")
            : "D-PAD + OK TO SELECT";
        uiPaint.setColor(!connectedPadIds.isEmpty() ? 0xFF73FF73 : 0xB8FFFFFF); uiPaint.setTextSize(19f);
        c.drawText(hint, left + pw - 36, top + 50, uiPaint);

        float rowY = top + 96f;
        float rowH = (ph - 210f) / 11f;
        for (int i = 0; i < 4; i++) {
            boolean focused = (lobbyFocus == i);
            if (focused) {
                uiPaint.setColor(0x38FFFF00);
                uiRect.set(left + 20, rowY - rowH * 0.65f, left + pw - 20, rowY + rowH * 0.25f);
                c.drawRoundRect(uiRect, 6, 6, uiPaint);
            }
            uiPaint.setColor(VectorRenderer.PLAYER_PRIMARY[i]);
            c.drawCircle(left + 48, rowY - rowH * 0.20f, 10, uiPaint);
            uiPaint.setTextAlign(Paint.Align.LEFT); uiPaint.setTextSize(24f);
            c.drawText("P" + (i + 1), left + 70, rowY - rowH * 0.05f, uiPaint);
            if (model.teamPlay) {
                int tid = CombatAndMatchModel.teamID(i);
                uiPaint.setColor(tid == 0 ? 0xFF8FF5FF : 0xFFFF6B47);
                c.drawRect(left + 114, rowY - rowH * 0.45f, left + 158, rowY + rowH * 0.03f, uiPaint);
                uiPaint.setColor(0xFF000000); uiPaint.setTextSize(18f); uiPaint.setTextAlign(Paint.Align.CENTER);
                c.drawText("T" + (tid + 1), left + 136, rowY - rowH * 0.08f, uiPaint);
            }
            uiPaint.setTextAlign(Paint.Align.LEFT); uiPaint.setTextSize(24f);
            uiPaint.setColor(seatKinds[i].isActive() ? 0xFFFFFFFF : 0x73FFFFFF);
            int padNum = (seatKinds[i] == SeatKind.CONTROLLER) ? padSlotNumber(seatDeviceIds[i]) : (i + 1);
            c.drawText(seatKinds[i].label(padNum), left + (model.teamPlay ? 174 : 122), rowY - rowH * 0.05f, uiPaint);
            if (sessionWins[i] > 0) {
                uiPaint.setTextAlign(Paint.Align.RIGHT); uiPaint.setColor(0xFFFFFF00);
                c.drawText("W:" + sessionWins[i], left + pw - 40, rowY - rowH * 0.05f, uiPaint);
            }
            rowY += rowH;
        }

        rowY += 10;
        String[][] opts = new String[][] {
            { "MODE", model.victoryMode == CombatAndMatchModel.VictoryMode.LIVES_ELIMINATION && model.arenaTwist == CombatAndMatchModel.ArenaTwist.SUDDEN_DEATH ? "1 LIFE (SUDDEN)" : model.victoryMode.label },
            { "MAP", arenaMap.label },
            { "BALLOONS", model.balloonsEnabled ? "ON (+1 LIFE / 5 PTS)" : "OFF" },
            { "RULES", model.arenaTwist.label },
            { "TEAMS", model.teamPlay ? "2V2 (BLU+GRN vs ORG+PRP)" : "FREE FOR ALL" },
            { "SKY", skyTheme.label },
            { "AUDIO", sound.isMuted() ? "MUTED" : "ON" }
        };
        for (int k = 0; k < opts.length; k++) {
            int fi = 4 + k;
            if (lobbyFocus == fi) {
                uiPaint.setColor(0x38FFFF00);
                uiRect.set(left + 20, rowY - rowH * 0.65f, left + pw - 20, rowY + rowH * 0.25f);
                c.drawRoundRect(uiRect, 6, 6, uiPaint);
            }
            uiPaint.setTextAlign(Paint.Align.LEFT); uiPaint.setTextSize(21f);
            uiPaint.setColor(0xA6FFFFFF);
            c.drawText(opts[k][0], left + 40, rowY - rowH * 0.05f, uiPaint);
            uiPaint.setTextSize(23f);
            uiPaint.setColor(0xFFFFFFFF);
            c.drawText(opts[k][1], left + 185, rowY - rowH * 0.05f, uiPaint);
            rowY += rowH;
        }

        boolean ready = canStart();
        float btnTop = top + ph - 74f;
        uiRect.set(left + 32, btnTop, left + pw - 32, btnTop + 52f);
        uiPaint.setColor(ready ? (lobbyFocus == 11 ? 0xFF75FF4C : 0xFF4EC236) : 0x26FFFFFF);
        c.drawRoundRect(uiRect, 8, 8, uiPaint);
        if (lobbyFocus == 11) {
            uiStroke.setColor(0xFFFFFFFF); uiStroke.setStrokeWidth(3f);
            c.drawRoundRect(uiRect, 8, 8, uiStroke);
        }
        uiPaint.setTextAlign(Paint.Align.CENTER); uiPaint.setTextSize(28f);
        uiPaint.setColor(ready ? 0xFF000000 : 0x80FFFFFF);
        c.drawText(ready ? "START MATCH" : (model.teamPlay ? "NEED BOTH TEAMS" : "NEED 2+ PILOTS"),
            uiRect.centerX(), uiRect.centerY() + 9, uiPaint);
    }

    private void drawPauseOverlay(Canvas c, float w, float h) {
        uiRect.set(w * 0.5f - 280, h * 0.5f - 80, w * 0.5f + 280, h * 0.5f + 80);
        uiPaint.setColor(0xDD000000); c.drawRect(uiRect, uiPaint);
        uiStroke.setColor(0xCCFFFFFF); uiStroke.setStrokeWidth(3); c.drawRect(uiRect, uiStroke);
        uiPaint.setTextAlign(Paint.Align.CENTER);
        uiPaint.setColor(0xFFFFFF00); uiPaint.setTextSize(46f);
        c.drawText(";; PAUSED ;;", w * 0.5f, h * 0.5f - 8, uiPaint);
        uiPaint.setColor(0xFFFFFFFF); uiPaint.setTextSize(22f);
        c.drawText("MENU TO RESUME   ·   BACK FOR LOBBY", w * 0.5f, h * 0.5f + 40, uiPaint);
    }

    private void drawGameOverOverlay(Canvas c, float w, float h) {
        float ph = 340f + model.awards.size() * 34f;
        uiRect.set(w * 0.5f - 360, h * 0.5f - ph * 0.5f, w * 0.5f + 360, h * 0.5f + ph * 0.5f);
        uiPaint.setColor(0xE0000000); c.drawRoundRect(uiRect, 12, 12, uiPaint);
        uiStroke.setColor(0xD9FFFFFF); uiStroke.setStrokeWidth(3); c.drawRoundRect(uiRect, 12, 12, uiStroke);
        uiPaint.setTextAlign(Paint.Align.CENTER);

        uiPaint.setColor(0xFFFFFF00); uiPaint.setTextSize(56f);
        c.drawText("GAME OVER", w * 0.5f, uiRect.top + 82, uiPaint);

        if (model.winnerTeamID != null) {
            uiPaint.setColor(model.winnerTeamID == 0 ? 0xFF8FF5FF : 0xFFFF8F24); uiPaint.setTextSize(34f);
            c.drawText("TEAM " + CombatAndMatchModel.teamLabel(model.winnerTeamID) + " WINS", w * 0.5f, uiRect.top + 140, uiPaint);
        } else if (model.winnerPlayerID != null) {
            uiPaint.setColor(VectorRenderer.PLAYER_PRIMARY[model.winnerPlayerID]); uiPaint.setTextSize(36f);
            c.drawText("PLAYER " + (model.winnerPlayerID + 1) + " IS THE WINNER", w * 0.5f, uiRect.top + 140, uiPaint);
        } else {
            uiPaint.setColor(0xFFFFFFFF); uiPaint.setTextSize(36f);
            c.drawText("IT'S A DRAW", w * 0.5f, uiRect.top + 140, uiPaint);
        }

        float ay = uiRect.top + 200;
        uiPaint.setTextSize(22f);
        for (CombatAndMatchModel.Award aw : model.awards) {
            uiPaint.setColor(0xFFFFFF00);
            c.drawText(aw.title + "  ·  P" + (aw.playerID + 1) + "  ·  " + aw.detail, w * 0.5f, ay, uiPaint);
            ay += 34;
        }

        uiPaint.setColor(0xE6FFFFFF); uiPaint.setTextSize(22f);
        c.drawText("PRESS OK OR START FOR LOBBY", w * 0.5f, uiRect.bottom - 38, uiPaint);
    }
}
