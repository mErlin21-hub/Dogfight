package com.cleanroom.dogfighttv;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 1:1 port of CombatModel.swift + MatchModel.swift with v0.6.1 feature parity:
 * FFA & 2v2 Team Play, Standard / Sudden Death / Dynamic Wind, collidable Barrage Balloons
 * & Armored Zeppelins awarding +1 LIFE per 5 points, and post-match awards.
 */
public final class CombatAndMatchModel {
    public enum VictoryMode {
        LIVES_ELIMINATION("10 LIVES"),
        KILL_LIMIT("10 KILLS"),
        TIME_LIMIT("3 MIN TIME");

        public final String label;

        VictoryMode(String label) {
            this.label = label;
        }

        public VictoryMode next() {
            VictoryMode[] all = values();
            return all[(ordinal() + 1) % all.length];
        }
    }

    public enum ArenaTwist {
        STANDARD("STANDARD"),
        SUDDEN_DEATH("SUDDEN DEATH (1 LIFE)"),
        DYNAMIC_WIND("DYNAMIC WIND");

        public final String label;

        ArenaTwist(String label) {
            this.label = label;
        }

        public ArenaTwist next() {
            ArenaTwist[] all = values();
            return all[(ordinal() + 1) % all.length];
        }
    }

    public enum MatchPhase {
        WAITING, RUNNING, FINISHED
    }

    public enum PlanePhase {
        RUNWAY, FLYING, RECOVERY, DEAD, ELIMINATED
    }

    public static final class Input {
        public final double turn;
        public final boolean fire;

        public Input(double turn, boolean fire) {
            this.turn = turn;
            this.fire = fire;
        }

        public static final Input NONE = new Input(0, false);
    }

    public static final class Plane {
        public final int playerID;
        public double x, y, vx, vy, angle;
        public FlightModelOriginal.State orig;
        public PlanePhase phase;
        public boolean isAlive;
        public int score;
        public int balloonPoints;
        public int livesRemaining;

        public Plane(int playerID, FlightModelOriginal origModel, int lives) {
            this.playerID = playerID;
            this.orig = FlightModelOriginal.runwayState(playerID, lives);
            syncFromOrig(origModel);
            this.phase = PlanePhase.RUNWAY;
            this.isAlive = true;
            this.livesRemaining = lives;
        }

        public Plane copy() {
            Plane p = new Plane(this.playerID);
            p.x = this.x; p.y = this.y; p.vx = this.vx; p.vy = this.vy; p.angle = this.angle;
            p.orig = this.orig.copy();
            p.phase = this.phase; p.isAlive = this.isAlive;
            p.score = this.score; p.balloonPoints = this.balloonPoints;
            p.livesRemaining = this.livesRemaining;
            return p;
        }

        private Plane(int playerID) { this.playerID = playerID; }

        public void syncFromOrig(FlightModelOriginal origModel) {
            double[] pos = origModel.toArenaPosition(orig.x, orig.y);
            double[] vel = origModel.toArenaVelocity(orig.vx, orig.vy);
            this.x = pos[0];
            this.y = pos[1];
            this.vx = vel[0];
            this.vy = vel[1];
            this.angle = FlightModelOriginal.flightAngle(orig.heading);
        }
    }

    public static final class Bullet {
        public final int ownerID;
        public double x, y, vx, vy, age;
        public boolean isAlive = true;
        public FlightModelOriginal.Projectile orig;

        public Bullet(int ownerID, double x, double y, double vx, double vy, FlightModelOriginal.Projectile orig) {
            this.ownerID = ownerID;
            this.x = x; this.y = y; this.vx = vx; this.vy = vy;
            this.orig = orig;
        }
    }

    public static final class Balloon {
        public final int id;
        public double x, y, vx, vy;
        public final double radius;
        public int hp;
        public final int maxHP;
        public final int points;
        public final boolean isZeppelin;
        public boolean isAlive = true;

        public Balloon(int id, double x, double y, double vx, double radius, int hp, int points, boolean isZeppelin) {
            this.id = id; this.x = x; this.y = y; this.vx = vx; this.vy = 0;
            this.radius = radius; this.hp = hp; this.maxHP = hp;
            this.points = points; this.isZeppelin = isZeppelin;
        }
    }

    public static final class Hit {
        public final int shooterID, targetID;
        public Hit(int shooterID, int targetID) {
            this.shooterID = shooterID; this.targetID = targetID;
        }
    }

    public static final class BalloonPop {
        public final Integer shooterID; // null on plane collision
        public final double x, y;
        public final int points;
        public final boolean isZeppelin;

        public BalloonPop(Integer shooterID, double x, double y, int points, boolean isZeppelin) {
            this.shooterID = shooterID; this.x = x; this.y = y;
            this.points = points; this.isZeppelin = isZeppelin;
        }
    }

    public static final class Award {
        public final String title;
        public final int playerID;
        public final String detail;
        public Award(String title, int playerID, String detail) {
            this.title = title; this.playerID = playerID; this.detail = detail;
        }
    }

    public static final class PlayerStats {
        public int shotsFired, bulletKills, midAirCollisions, environmentCrashes, stalls;
    }

    public static final class StepResult {
        public final List<Hit> hits = new ArrayList<>();
        public final List<BalloonPop> balloonPops = new ArrayList<>();
        public final List<double[]> balloonArmorHits = new ArrayList<>();
        public final List<Integer> extraLivesAwarded = new ArrayList<>();
        public final List<Bullet> newBullets = new ArrayList<>();
        public boolean finished = false;
    }

    public static final double ARENA_W = 1920.0;
    public static final double PLANE_RADIUS = 24.0;
    public static final double BULLET_RADIUS = 6.0;
    public static final int BALLOON_POINTS_FOR_EXTRA_LIFE = 5;

    public final FlightModelOriginal origModel = new FlightModelOriginal();
    public VictoryMode victoryMode = VictoryMode.LIVES_ELIMINATION;
    public ArenaTwist arenaTwist = ArenaTwist.STANDARD;
    public boolean teamPlay = false;
    public boolean balloonsEnabled = false;
    public int killLimit = 10;
    public double timeLimit = 180.0;

    public MatchPhase phase = MatchPhase.WAITING;
    public double timeRemaining = 180.0;
    public Integer winnerPlayerID = null;
    public Integer winnerTeamID = null;

    public final boolean[] seatActive = new boolean[] { true, true, false, false };
    public final List<Plane> planes = new ArrayList<>();
    public final List<Bullet> bullets = new ArrayList<>();
    public final List<Balloon> balloons = new ArrayList<>();
    public final Map<Integer, PlayerStats> stats = new HashMap<>();
    public final List<Award> awards = new ArrayList<>();

    public double windElapsed = 0;
    public int currentWindFixedPerTick = 0;
    private int nextBalloonID = 1;
    private double balloonSpawnCooldown = 0;
    private long rngState = 0xD06F1E7L;

    public static int teamID(int playerID) {
        return Math.abs(playerID) % 2;
    }

    public static String teamLabel(int teamID) {
        return teamID == 0 ? "BLUE + GREEN" : "ORANGE + PURPLE";
    }

    public CombatAndMatchModel() {
        resetMatch(FlightModelOriginal.ArenaMap.AIRFIELD);
    }

    public void resetMatch(FlightModelOriginal.ArenaMap map) {
        origModel.map = map;
        planes.clear();
        bullets.clear();
        balloons.clear();
        stats.clear();
        awards.clear();
        phase = MatchPhase.WAITING;
        timeRemaining = timeLimit;
        winnerPlayerID = null;
        winnerTeamID = null;
        windElapsed = 0;
        currentWindFixedPerTick = 0;
        nextBalloonID = 1;
        balloonSpawnCooldown = 0;
        int lives = arenaTwist == ArenaTwist.SUDDEN_DEATH ? 1 : 10;
        for (int i = 0; i < 4; i++) {
            planes.add(new Plane(i, origModel, lives));
            stats.put(i, new PlayerStats());
        }
    }

    public void startMatch(FlightModelOriginal.ArenaMap map) {
        origModel.map = map;
        bullets.clear();
        balloons.clear();
        awards.clear();
        timeRemaining = timeLimit;
        winnerPlayerID = null;
        winnerTeamID = null;
        windElapsed = 0;
        currentWindFixedPerTick = 0;
        nextBalloonID = 1;
        balloonSpawnCooldown = 0;
        int lives = arenaTwist == ArenaTwist.SUDDEN_DEATH ? 1 : 10;
        for (Plane p : planes) {
            stats.put(p.playerID, new PlayerStats());
            p.score = 0;
            p.balloonPoints = 0;
            if (seatActive[p.playerID]) {
                p.orig = FlightModelOriginal.runwayState(p.playerID, lives);
                p.syncFromOrig(origModel);
                p.phase = PlanePhase.RUNWAY;
                p.isAlive = true;
                p.livesRemaining = lives;
            } else {
                p.orig = FlightModelOriginal.runwayState(p.playerID, 0);
                p.orig.mode = FlightModelOriginal.Mode.INACTIVE;
                p.syncFromOrig(origModel);
                p.phase = PlanePhase.ELIMINATED;
                p.isAlive = false;
                p.livesRemaining = 0;
            }
        }
        phase = MatchPhase.RUNNING;
    }

    public Plane[] snapshotPlanes() {
        Plane[] arr = new Plane[planes.size()];
        for (int i = 0; i < planes.size(); i++) {
            arr[i] = planes.get(i).copy();
        }
        return arr;
    }

    public StepResult step(Input[] inputs, double dt) {
        StepResult res = new StepResult();
        if (phase != MatchPhase.RUNNING) return res;

        timeRemaining = Math.max(0, timeRemaining - dt);

        if (arenaTwist == ArenaTwist.DYNAMIC_WIND) {
            windElapsed += dt;
            double wave = Math.sin(windElapsed * 0.11) * 0.72 + Math.sin(windElapsed * 0.24 + 0.9) * 0.28;
            currentWindFixedPerTick = (int) Math.round(wave * 110.0);
        } else {
            currentWindFixedPerTick = 0;
        }
        int activeWind = currentWindFixedPerTick;

        for (Plane plane : planes) {
            Input inp = (plane.playerID >= 0 && plane.playerID < inputs.length && inputs[plane.playerID] != null)
                ? inputs[plane.playerID] : Input.NONE;

            if (plane.isAlive) {
                int activeProj = 0;
                for (Bullet b : bullets) {
                    if (b.isAlive && b.ownerID == plane.playerID) activeProj++;
                }
                int turnCtrl = inp.turn < -0.05 ? -4 : (inp.turn > 0.05 ? 4 : 0);
                boolean actionAvail = plane.orig.mode == FlightModelOriginal.Mode.PRELAUNCH
                    || plane.orig.mode == FlightModelOriginal.Mode.RUNWAY
                    || activeProj < 2;
                int mask = origModel.overlapsObstacle(plane.orig)
                    ? FlightModelOriginal.playfield1CollisionBit(plane.playerID) : 0;
                plane.orig.livesRemaining = plane.livesRemaining;
                FlightModelOriginal.StepResult sr = origModel.step(
                    plane.orig, new FlightModelOriginal.Input(turnCtrl, inp.fire && actionAvail), mask
                );
                FlightModelOriginal.State stepped = sr.state;
                if (activeWind != 0 && (stepped.mode == FlightModelOriginal.Mode.FLIGHT
                        || stepped.mode == FlightModelOriginal.Mode.RECOVERY)) {
                    stepped.x += activeWind;
                }
                stepped.x = origModel.wrapWorldX(stepped.x);
                plane.orig = stepped;
                plane.syncFromOrig(origModel);
                plane.livesRemaining = stepped.livesRemaining;
                syncPhase(plane);

                if (sr.projectile != null) {
                    double[] bp = origModel.toProjectilePosition(sr.projectile);
                    double[] bv = origModel.toProjectileVelocity(sr.projectile);
                    Bullet b = new Bullet(plane.playerID, bp[0], bp[1], bv[0], bv[1], sr.projectile);
                    bullets.add(b);
                    res.newBullets.add(b);
                    stats.get(plane.playerID).shotsFired++;
                }
            } else if (plane.orig.mode == FlightModelOriginal.Mode.EXPLODING) {
                plane.orig.livesRemaining = plane.livesRemaining;
                FlightModelOriginal.StepResult sr = origModel.step(
                    plane.orig, new FlightModelOriginal.Input(0, false), 0
                );
                plane.orig = sr.state;
                plane.livesRemaining = sr.state.livesRemaining;
                if (plane.orig.mode == FlightModelOriginal.Mode.INACTIVE
                        || ((plane.orig.mode == FlightModelOriginal.Mode.PRELAUNCH
                            || plane.orig.mode == FlightModelOriginal.Mode.RUNWAY) && plane.livesRemaining <= 0)) {
                    plane.phase = PlanePhase.ELIMINATED;
                    plane.isAlive = false;
                } else if (plane.orig.mode == FlightModelOriginal.Mode.PRELAUNCH
                        || plane.orig.mode == FlightModelOriginal.Mode.RUNWAY) {
                    plane.orig = FlightModelOriginal.runwayState(plane.playerID, plane.livesRemaining);
                    plane.phase = PlanePhase.RUNWAY;
                    plane.isAlive = true;
                }
                plane.syncFromOrig(origModel);
            }
        }

        // Step bullets
        for (Bullet b : bullets) {
            if (!b.isAlive) continue;
            b.age += dt;
            FlightModelOriginal.Projectile stepped = origModel.stepProjectile(b.orig, activeWind / 3);
            if (stepped == null) {
                b.isAlive = false;
            } else {
                b.orig = stepped;
                double[] bp = origModel.toProjectilePosition(stepped);
                double[] bv = origModel.toProjectileVelocity(stepped);
                b.x = bp[0]; b.y = bp[1]; b.vx = bv[0]; b.vy = bv[1];
            }
        }

        // Plane vs Plane mid-air collisions
        for (int i = 0; i < planes.size(); i++) {
            for (int j = i + 1; j < planes.size(); j++) {
                Plane a = planes.get(i);
                Plane b = planes.get(j);
                if (!a.isAlive || !b.isAlive || !isAirborne(a.phase) || !isAirborne(b.phase)) continue;
                if (teamPlay && teamID(a.playerID) == teamID(b.playerID)) continue;
                if (wrappedDist(a.x, a.y, b.x, b.y) <= PLANE_RADIUS * 2.0) {
                    triggerExplosion(a);
                    triggerExplosion(b);
                    res.hits.add(new Hit(b.playerID, a.playerID));
                    res.hits.add(new Hit(a.playerID, b.playerID));
                    stats.get(a.playerID).midAirCollisions++;
                    stats.get(b.playerID).midAirCollisions++;
                }
            }
        }

        // Bullet vs Plane hits
        for (Bullet bullet : bullets) {
            if (!bullet.isAlive) continue;
            for (Plane target : planes) {
                if (!target.isAlive || target.playerID == bullet.ownerID) continue;
                if (teamPlay && teamID(bullet.ownerID) == teamID(target.playerID)) continue;
                double dx = target.x - bullet.x;
                double dy = target.y - bullet.y;
                if (Math.hypot(dx, dy) <= PLANE_RADIUS + BULLET_RADIUS) {
                    bullet.isAlive = false;
                    triggerExplosion(target);
                    res.hits.add(new Hit(bullet.ownerID, target.playerID));
                    Plane shooter = findPlane(bullet.ownerID);
                    if (shooter != null) {
                        shooter.score++;
                        stats.get(shooter.playerID).bulletKills++;
                    }
                    break;
                }
            }
        }

        bullets.removeIf(b -> !b.isAlive);

        if (balloonsEnabled) {
            stepBalloons(activeWind, dt, res);
            bullets.removeIf(b -> !b.isAlive);
            balloons.removeIf(b -> !b.isAlive);
        }

        checkVictory(res);
        return res;
    }

    private void stepBalloons(int activeWind, double dt, StepResult res) {
        balloonSpawnCooldown = Math.max(0, balloonSpawnCooldown - dt);
        int alive = balloons.size();
        if (alive < 3 || (alive < 4 && balloonSpawnCooldown <= 0)) {
            int id = nextBalloonID++;
            boolean isZep = (id % 4 == 0);
            boolean fromLeft = randDouble(0, 1) < 0.5;
            double sx = fromLeft ? 40.0 : ARENA_W - 40.0;
            double spd = isZep ? randDouble(26, 42) : randDouble(38, 68);
            double sy = isZep ? randDouble(660, 830) : randDouble(340, 780);
            balloons.add(new Balloon(id, sx, sy, fromLeft ? spd : -spd, isZep ? 46 : 30, isZep ? 3 : 1, isZep ? 3 : 1, isZep));
            balloonSpawnCooldown = 1.8;
        }

        double windDriftX = activeWind * 0.45 * dt;
        for (Balloon b : balloons) {
            b.x += b.vx * dt + windDriftX;
            if (b.x < 0) b.x += ARENA_W;
            if (b.x > ARENA_W) b.x -= ARENA_W;
            double bob = Math.sin(windElapsed * 1.4 + b.id * 1.7) * (b.isZeppelin ? 5.0 : 12.0);
            b.y = Math.min(860, Math.max(310, b.y + bob * dt));
        }

        // Plane vs Balloon collisions
        for (Plane p : planes) {
            if (!p.isAlive || !isAirborne(p.phase)) continue;
            for (Balloon b : balloons) {
                if (!b.isAlive) continue;
                if (wrappedDist(p.x, p.y, b.x, b.y) <= PLANE_RADIUS + b.radius * 0.85) {
                    triggerExplosion(p);
                    stats.get(p.playerID).environmentCrashes++;
                    b.hp -= 2;
                    if (b.hp <= 0) {
                        b.isAlive = false;
                        res.balloonPops.add(new BalloonPop(null, b.x, b.y, 0, b.isZeppelin));
                    } else {
                        res.balloonArmorHits.add(new double[] { b.x, b.y });
                    }
                    break;
                }
            }
        }

        // Bullet vs Balloon hits -> +1 LIFE every 5 points
        for (Bullet bullet : bullets) {
            if (!bullet.isAlive) continue;
            for (Balloon b : balloons) {
                if (!b.isAlive) continue;
                if (wrappedDist(bullet.x, bullet.y, b.x, b.y) <= b.radius + BULLET_RADIUS) {
                    bullet.isAlive = false;
                    b.hp -= 1;
                    if (b.hp <= 0) {
                        b.isAlive = false;
                        res.balloonPops.add(new BalloonPop(bullet.ownerID, b.x, b.y, b.points, b.isZeppelin));
                        Plane shooter = findPlane(bullet.ownerID);
                        if (shooter != null) {
                            shooter.balloonPoints += b.points;
                            while (shooter.balloonPoints >= BALLOON_POINTS_FOR_EXTRA_LIFE) {
                                shooter.balloonPoints -= BALLOON_POINTS_FOR_EXTRA_LIFE;
                                shooter.livesRemaining += 1;
                                shooter.orig.livesRemaining = shooter.livesRemaining;
                                res.extraLivesAwarded.add(shooter.playerID);
                            }
                        }
                    } else {
                        res.balloonArmorHits.add(new double[] { b.x, b.y });
                    }
                    break;
                }
            }
        }
    }

    private void checkVictory(StepResult res) {
        Set<Integer> activeIDs = new HashSet<>();
        for (int i = 0; i < 4; i++) {
            if (seatActive[i]) activeIDs.add(i);
        }

        if (teamPlay) {
            switch (victoryMode) {
                case LIVES_ELIMINATION: {
                    Set<Integer> survivingTeams = new HashSet<>();
                    for (Plane p : planes) {
                        if (activeIDs.contains(p.playerID) && p.livesRemaining > 0) {
                            survivingTeams.add(teamID(p.playerID));
                        }
                    }
                    if (survivingTeams.size() <= 1) {
                        winnerTeamID = survivingTeams.isEmpty() ? null : survivingTeams.iterator().next();
                        winnerPlayerID = winnerTeamID == null ? null : topScorerOnTeam(activeIDs, winnerTeamID);
                        finish(res, activeIDs);
                    }
                    break;
                }
                case KILL_LIMIT: {
                    int[] ts = teamScores(activeIDs);
                    if (ts[0] >= killLimit) {
                        winnerTeamID = 0; winnerPlayerID = topScorerOnTeam(activeIDs, 0); finish(res, activeIDs);
                    } else if (ts[1] >= killLimit) {
                        winnerTeamID = 1; winnerPlayerID = topScorerOnTeam(activeIDs, 1); finish(res, activeIDs);
                    } else if (timeRemaining <= 0) {
                        winnerTeamID = ts[0] == ts[1] ? null : (ts[0] > ts[1] ? 0 : 1);
                        winnerPlayerID = winnerTeamID == null ? null : topScorerOnTeam(activeIDs, winnerTeamID);
                        finish(res, activeIDs);
                    }
                    break;
                }
                case TIME_LIMIT:
                    if (timeRemaining <= 0) {
                        int[] ts = teamScores(activeIDs);
                        winnerTeamID = ts[0] == ts[1] ? null : (ts[0] > ts[1] ? 0 : 1);
                        winnerPlayerID = winnerTeamID == null ? null : topScorerOnTeam(activeIDs, winnerTeamID);
                        finish(res, activeIDs);
                    }
                    break;
            }
        } else {
            switch (victoryMode) {
                case LIVES_ELIMINATION: {
                    List<Plane> contenders = new ArrayList<>();
                    for (Plane p : planes) {
                        if (activeIDs.contains(p.playerID) && p.livesRemaining > 0) contenders.add(p);
                    }
                    if (contenders.size() <= 1) {
                        winnerTeamID = null;
                        winnerPlayerID = contenders.isEmpty() ? null : contenders.get(0).playerID;
                        finish(res, activeIDs);
                    }
                    break;
                }
                case KILL_LIMIT:
                    for (Plane p : planes) {
                        if (activeIDs.contains(p.playerID) && p.score >= killLimit) {
                            winnerTeamID = null; winnerPlayerID = p.playerID; finish(res, activeIDs); return;
                        }
                    }
                    if (timeRemaining <= 0) {
                        winnerTeamID = null; winnerPlayerID = topScorer(activeIDs); finish(res, activeIDs);
                    }
                    break;
                case TIME_LIMIT:
                    if (timeRemaining <= 0) {
                        winnerTeamID = null; winnerPlayerID = topScorer(activeIDs); finish(res, activeIDs);
                    }
                    break;
            }
        }
    }

    private void finish(StepResult res, Set<Integer> activeIDs) {
        phase = MatchPhase.FINISHED;
        res.finished = true;
        computeAwards(activeIDs);
    }

    private void computeAwards(Set<Integer> activeIDs) {
        awards.clear();
        List<Integer> ids = new ArrayList<>(activeIDs);
        ids.sort(Integer::compareTo);

        // TOP ACE
        Integer topAce = null; int maxKills = 0;
        for (int id : ids) {
            int k = stats.get(id).bulletKills;
            if (k > maxKills) { maxKills = k; topAce = id; }
        }
        if (topAce != null) {
            awards.add(new Award("TOP ACE", topAce, maxKills + (maxKills == 1 ? " KILL" : " KILLS")));
        }

        // SHARPSHOOTER
        Integer sharp = null; double bestAcc = -1;
        for (int id : ids) {
            PlayerStats st = stats.get(id);
            if (st.shotsFired >= 4 && st.bulletKills >= 1) {
                double acc = (double) st.bulletKills / st.shotsFired;
                if (acc > bestAcc) { bestAcc = acc; sharp = id; }
            }
        }
        if (sharp != null) {
            awards.add(new Award("SHARPSHOOTER", sharp, Math.round(bestAcc * 100.0) + "% HIT"));
        }

        // KAMIKAZE
        Integer kam = null; int maxMid = 0;
        for (int id : ids) {
            int m = stats.get(id).midAirCollisions;
            if (m > maxMid) { maxMid = m; kam = id; }
        }
        if (kam != null) {
            awards.add(new Award("KAMIKAZE", kam, maxMid + " MID-AIR"));
        }

        // GRAVITY'S FRIEND
        Integer grav = null; int maxCr = 1;
        for (int id : ids) {
            int c = stats.get(id).environmentCrashes;
            if (c > maxCr) { maxCr = c; grav = id; }
        }
        if (grav != null) {
            awards.add(new Award("GRAVITY'S FRIEND", grav, maxCr + " CRASHES"));
        }

        if (awards.size() > 3) {
            awards.subList(3, awards.size()).clear();
        }
    }

    private int[] teamScores(Set<Integer> activeIDs) {
        int[] ts = new int[2];
        for (Plane p : planes) {
            if (activeIDs.contains(p.playerID)) ts[teamID(p.playerID)] += p.score;
        }
        return ts;
    }

    private Integer topScorer(Set<Integer> activeIDs) {
        return planes.stream()
            .filter(p -> activeIDs.contains(p.playerID))
            .min(Comparator.<Plane>comparingInt(p -> -p.score).thenComparingInt(p -> p.playerID))
            .map(p -> p.playerID).orElse(null);
    }

    private Integer topScorerOnTeam(Set<Integer> activeIDs, int t) {
        return planes.stream()
            .filter(p -> activeIDs.contains(p.playerID) && teamID(p.playerID) == t)
            .min(Comparator.<Plane>comparingInt(p -> -p.score).thenComparingInt(p -> p.playerID))
            .map(p -> p.playerID).orElse(null);
    }

    private Plane findPlane(int id) {
        for (Plane p : planes) {
            if (p.playerID == id) return p;
        }
        return null;
    }

    private void triggerExplosion(Plane p) {
        p.orig = new FlightModelOriginal.State(
            p.orig.x, p.orig.y, p.orig.speed, p.orig.vx, p.orig.vy,
            0x7F, 0, false, 4, p.orig.collisionWord,
            FlightModelOriginal.Mode.EXPLODING, p.livesRemaining
        );
        p.phase = PlanePhase.DEAD;
        p.isAlive = false;
        p.vx = 0; p.vy = 0;
    }

    private void syncPhase(Plane p) {
        switch (p.orig.mode) {
            case INACTIVE: p.phase = PlanePhase.ELIMINATED; p.isAlive = false; break;
            case PRELAUNCH:
            case RUNWAY: p.phase = PlanePhase.RUNWAY; break;
            case FLIGHT: p.phase = PlanePhase.FLYING; break;
            case RECOVERY: p.phase = PlanePhase.RECOVERY; break;
            case EXPLODING: p.phase = PlanePhase.DEAD; p.isAlive = false; break;
        }
    }

    private boolean isAirborne(PlanePhase ph) {
        return ph == PlanePhase.FLYING || ph == PlanePhase.RECOVERY;
    }

    private double wrappedDist(double x1, double y1, double x2, double y2) {
        double dx = Math.abs(x1 - x2);
        double wx = Math.min(dx, Math.max(0, ARENA_W - dx));
        return Math.hypot(wx, y1 - y2);
    }

    private long nextRand() {
        rngState = rngState * 6364136223846793005L + 1L;
        return rngState;
    }

    private double randDouble(double lo, double hi) {
        double u = ((nextRand() >>> 11) & ((1L << 53) - 1)) / (double) (1L << 53);
        return lo + (hi - lo) * u;
    }
}
