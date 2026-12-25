package com.cleanroom.dogfighttv;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * 1:1 Java port of BotPilot.swift: smooth anti-twitch steering, zero-drag shallow climbs,
 * shuffled staggered launches, high-altitude zooms, CPA plane + balloon collision avoidance,
 * difficulty tiers (EASY / NORMAL / ACE), and opportunistic stall-recovery fire.
 */
public final class BotPilot {
    public enum Difficulty {
        EASY("AI BOT · EASY", "EASY", 16, 24, 0.22, 0.55, 38, 68, 28, 46, 0.22, 0.40),
        NORMAL("AI BOT · NORMAL", "BOT", 10, 17, 0.10, 1.00, 22, 46, 16, 30, 0.28, 0.58),
        ACE("AI BOT · ACE", "ACE", 6, 10, 0.04, 1.20, 12, 24, 10, 18, 0.45, 0.72);

        public final String label, shortTag;
        final int reactLo, reactHi;
        final double aimDrift, leadMult;
        final int fireLo, fireHi, recFireLo, recFireHi;
        final double zoomLo, zoomHi;

        Difficulty(String label, String shortTag, int reactLo, int reactHi, double aimDrift,
                   double leadMult, int fireLo, int fireHi, int recFireLo, int recFireHi,
                   double zoomLo, double zoomHi) {
            this.label = label; this.shortTag = shortTag;
            this.reactLo = reactLo; this.reactHi = reactHi;
            this.aimDrift = aimDrift; this.leadMult = leadMult;
            this.fireLo = fireLo; this.fireHi = fireHi;
            this.recFireLo = recFireLo; this.recFireHi = recFireHi;
            this.zoomLo = zoomLo; this.zoomHi = zoomHi;
        }
    }

    private enum Maneuver { CLIMB_OUT, HIGH_ZOOM, PURSUE, SWEEPING_TURN, CRUISE, EVADE }

    private static final class Brain {
        long rng;
        boolean hasLaunchedOnce = false;
        FlightModelOriginal.Mode lastMode = FlightModelOriginal.Mode.INACTIVE;
        int launchDelay = 0;
        int extraRunwaySpeed = 0;
        double preferredAltitude = 600;
        double zoomTendency = 0.35;

        Maneuver maneuver = Maneuver.CRUISE;
        double manTargetY = 600;
        double manDir = 1;
        double manEvadeAngle = 0;
        Integer manTargetID = null;
        int manTicksLeft = 30;

        double heldTurn = 0;
        double lastNonZeroTurn = 0;
        int turnLock = 0;
        int straightLock = 0;
        int reversalCooldown = 0;
        int reactionCooldown = 0;
        int burstRemaining = 0;
        int fireCooldown = 18;
        double aimPhase = 0;

        Brain(long rng) { this.rng = rng; }

        long nextRand() {
            rng = rng * 6364136223846793005L + 1442695040888963407L;
            return rng;
        }

        int randInt(int lo, int hi) {
            if (hi <= lo) return lo;
            return lo + (int) (Math.abs(nextRand() >>> 17) % (hi - lo + 1));
        }

        double randDouble(double lo, double hi) {
            double u = ((nextRand() >>> 11) & ((1L << 53) - 1)) / (double) (1L << 53);
            return lo + (hi - lo) * u;
        }
    }

    private static final double[][] HANGAR_BANDS = new double[][] {
        { 0, 140 }, { 830, 1090 }, { 1780, 1920 }
    };
    private static final double ARENA_W = 1920.0;
    private static final double HALF_W = 960.0;

    private long seed;
    private final Map<Integer, Brain> brains = new HashMap<>();
    private final Map<Integer, Integer> launchSchedule = new HashMap<>();

    public BotPilot(long seed) { this.seed = seed; }

    public void reset(long newSeed) {
        this.seed = newSeed;
        brains.clear();
        launchSchedule.clear();
    }

    public CombatAndMatchModel.Input decide(
            int playerID,
            CombatAndMatchModel model,
            Difficulty diff,
            int tick
    ) {
        CombatAndMatchModel.Plane me = null;
        for (CombatAndMatchModel.Plane p : model.planes) {
            if (p.playerID == playerID) { me = p; break; }
        }
        if (me == null || !me.isAlive) return CombatAndMatchModel.Input.NONE;

        ensureSchedule();
        Brain b = brains.get(playerID);
        if (b == null) {
            long mixed = seed ^ ((long) (playerID + 1) * 0xBF58476D1CE4E5B9L) ^ 0x94D049BB133111EBL;
            b = new Brain(mixed);
            b.preferredAltitude = b.randDouble(500, 820);
            b.zoomTendency = b.randDouble(diff.zoomLo, diff.zoomHi);
            b.extraRunwaySpeed = b.randInt(0, 20);
            b.aimPhase = b.randDouble(0, Math.PI * 2);
            b.fireCooldown = b.randInt(diff.fireLo, diff.fireHi);
            brains.put(playerID, b);
        }

        CombatAndMatchModel.Input out = decideOriginal(me, model, diff, tick, b);
        b.lastMode = me.orig.mode;
        return out;
    }

    private void ensureSchedule() {
        if (!launchSchedule.isEmpty()) return;
        long r = seed ^ 0xD6E8FEB86659FD93L;
        int[] order = new int[] { 0, 1, 2, 3 };
        for (int i = 3; i >= 1; i--) {
            r = r * 6364136223846793005L + 1442695040888963407L;
            int j = (int) (Math.abs(r >>> 19) % (i + 1));
            int tmp = order[i]; order[i] = order[j]; order[j] = tmp;
        }
        int[][] slots = new int[][] { { 6, 16 }, { 26, 40 }, { 50, 66 }, { 76, 92 } };
        for (int i = 0; i < 4; i++) {
            r = r * 6364136223846793005L + 1442695040888963407L;
            int lo = slots[i][0], hi = slots[i][1];
            launchSchedule.put(order[i], lo + (int) (Math.abs(r >>> 17) % (hi - lo + 1)));
        }
    }

    private CombatAndMatchModel.Input decideOriginal(
            CombatAndMatchModel.Plane me,
            CombatAndMatchModel model,
            Difficulty diff,
            int tick,
            Brain b
    ) {
        FlightModelOriginal.State orig = me.orig;
        switch (orig.mode) {
            case INACTIVE:
            case EXPLODING:
                b.heldTurn = 0; b.lastNonZeroTurn = 0; b.turnLock = 0; b.straightLock = 0;
                b.reversalCooldown = 0; b.burstRemaining = 0;
                return CombatAndMatchModel.Input.NONE;

            case PRELAUNCH:
                if (b.lastMode != FlightModelOriginal.Mode.PRELAUNCH) {
                    if (!b.hasLaunchedOnce) {
                        Integer d = launchSchedule.get(me.playerID);
                        b.launchDelay = d != null ? d : 12;
                        b.hasLaunchedOnce = true;
                    } else {
                        b.launchDelay = b.randInt(20, 65);
                    }
                    b.extraRunwaySpeed = b.randInt(0, 20);
                    b.heldTurn = 0; b.lastNonZeroTurn = 0; b.turnLock = 0; b.straightLock = 0;
                    b.reversalCooldown = 0; b.burstRemaining = 0;
                }
                if (b.launchDelay > 0) {
                    b.launchDelay--;
                    return CombatAndMatchModel.Input.NONE;
                }
                return new CombatAndMatchModel.Input(0, true);

            case RUNWAY: {
                int thresh = 0x0180 + (Math.abs(me.playerID) % 2) * 0x001E + b.extraRunwaySpeed;
                boolean overhead = isPlaneOverhead(me, model, 175);
                if (orig.speed < thresh || (overhead && orig.speed < 0x0260)) {
                    b.heldTurn = 0;
                    return CombatAndMatchModel.Input.NONE;
                }
                int nibble = FlightModelOriginal.headingNibble(orig.heading);
                double liftTurn = (nibble == 0) ? 1 : -1;
                b.maneuver = Maneuver.CLIMB_OUT;
                b.manTargetY = b.randDouble(460, 780);
                b.manTicksLeft = b.randInt(55, 95);
                b.heldTurn = liftTurn;
                b.lastNonZeroTurn = liftTurn;
                b.turnLock = 6;
                b.straightLock = 0;
                return new CombatAndMatchModel.Input(liftTurn, false);
            }

            case RECOVERY: {
                b.burstRemaining = 0; b.turnLock = 0; b.straightLock = 0; b.reversalCooldown = 0;
                if (b.lastMode != FlightModelOriginal.Mode.RECOVERY) {
                    b.fireCooldown = Math.min(b.fireCooldown, 2);
                }
                if (b.fireCooldown > 0) b.fireCooldown--;
                int cur = FlightModelOriginal.headingNibble(orig.heading);
                int cw = (9 - cur + 12) % 12;
                double turn = cw == 0 ? 0 : (cw <= 6 ? 1 : -1);
                b.heldTurn = turn;

                boolean shouldFire = false;
                if (b.fireCooldown == 0) {
                    int myTeam = CombatAndMatchModel.teamID(me.playerID);
                    for (CombatAndMatchModel.Plane o : model.planes) {
                        if (o.playerID == me.playerID || !o.isAlive) continue;
                        if (model.teamPlay && CombatAndMatchModel.teamID(o.playerID) == myTeam) continue;
                        double[] v = wrappedVec(me.x, me.y, o.x, o.y);
                        double d = Math.hypot(v[0], v[1]);
                        if (d < 740 && Math.abs(wrapAngle(Math.atan2(v[1], v[0]) - me.angle)) < 0.28
                                && !(model.teamPlay && isTeammateInCone(me, model, d, 0.24))) {
                            shouldFire = true;
                            b.fireCooldown = b.randInt(diff.recFireLo, diff.recFireHi);
                            break;
                        }
                    }
                }
                if (!shouldFire && b.fireCooldown == 0) {
                    for (CombatAndMatchModel.Balloon bal : model.balloons) {
                        if (!bal.isAlive) continue;
                        double[] v = wrappedVec(me.x, me.y, bal.x, bal.y);
                        double d = Math.hypot(v[0], v[1]);
                        if (d < 740 && Math.abs(wrapAngle(Math.atan2(v[1], v[0]) - me.angle)) < 0.28) {
                            shouldFire = true;
                            b.fireCooldown = b.randInt(diff.recFireLo, diff.recFireHi);
                            break;
                        }
                    }
                }
                return new CombatAndMatchModel.Input(turn, shouldFire);
            }

            case FLIGHT:
            default:
                return decideFlight(me, model, diff, tick, b);
        }
    }

    private CombatAndMatchModel.Input decideFlight(
            CombatAndMatchModel.Plane me,
            CombatAndMatchModel model,
            Difficulty diff,
            int tick,
            Brain b
    ) {
        double angle = me.angle;
        boolean facesRight = Math.cos(angle) >= 0;
        int nibble = FlightModelOriginal.headingNibble(me.orig.heading);

        if (b.turnLock > 0) b.turnLock--;
        if (b.straightLock > 0) b.straightLock--;
        if (b.reversalCooldown > 0) b.reversalCooldown--;
        if (b.reactionCooldown > 0) b.reactionCooldown--;
        if (b.fireCooldown > 0) b.fireCooldown--;

        if (b.lastMode == FlightModelOriginal.Mode.RECOVERY) {
            b.maneuver = Maneuver.HIGH_ZOOM;
            b.manTargetY = b.randDouble(560, 820);
            b.manTicksLeft = b.randInt(60, 100);
            b.straightLock = 0;
        }
        if (b.manTicksLeft > 0) b.manTicksLeft--;

        Double avoid = computeAvoidance(me, model, facesRight);
        if (avoid != null && (b.maneuver != Maneuver.EVADE || b.manTicksLeft < 10)) {
            b.maneuver = Maneuver.EVADE;
            b.manEvadeAngle = avoid;
            b.manTicksLeft = b.randInt(22, 34);
        }

        CombatAndMatchModel.Plane planeTarget = selectTarget(me, model, b);
        CombatAndMatchModel.Balloon balTarget = selectBalloonTarget(me, model);
        boolean hasAim = false;
        boolean targetAirborne = false;
        boolean headOnClose = false;
        double targetDist = Double.MAX_VALUE;
        double aimErr = Math.PI;
        double directAngle = angle;

        boolean preferBal = false;
        if (balTarget != null) {
            if (planeTarget == null) preferBal = true;
            else {
                double[] pv = wrappedVec(me.x, me.y, planeTarget.x, planeTarget.y);
                double[] bv = wrappedVec(me.x, me.y, balTarget.x, balTarget.y);
                preferBal = Math.hypot(bv[0], bv[1]) < Math.hypot(pv[0], pv[1]) * 0.9;
            }
        }

        if (preferBal && balTarget != null) {
            hasAim = true; targetAirborne = true;
            double[] v = wrappedVec(me.x, me.y, balTarget.x, balTarget.y);
            targetDist = Math.hypot(v[0], v[1]);
            directAngle = Math.atan2(v[1], v[0]);
            aimErr = wrapAngle(directAngle - angle);
        } else if (planeTarget != null) {
            hasAim = true;
            targetAirborne = planeTarget.phase == CombatAndMatchModel.PlanePhase.FLYING
                || planeTarget.phase == CombatAndMatchModel.PlanePhase.RECOVERY;
            double[] v = wrappedVec(me.x, me.y, planeTarget.x, planeTarget.y);
            targetDist = Math.hypot(v[0], v[1]);
            double lead = Math.min(0.35, targetDist / 980.0) * diff.leadMult;
            double[] av = wrappedVec(me.x, me.y, planeTarget.x + planeTarget.vx * lead * 10.0, planeTarget.y + planeTarget.vy * lead * 10.0);
            directAngle = Math.atan2(av[1], av[0]);
            aimErr = wrapAngle(directAngle - angle);
            headOnClose = targetAirborne && targetDist < 220 && (me.vx * planeTarget.vx + me.vy * planeTarget.vy) < 0;
        }

        if (headOnClose && b.maneuver != Maneuver.EVADE) {
            boolean up = me.y < 320 || (me.y <= 760 && (me.playerID % 2 == 0));
            b.maneuver = Maneuver.EVADE;
            b.manEvadeAngle = up ? (facesRight ? 0.56 : Math.PI - 0.56) : (facesRight ? -0.56 : -(Math.PI - 0.56));
            b.manTicksLeft = b.randInt(20, 32);
        }

        transitionManeuver(me, planeTarget, b);

        boolean steepClimb = (nibble >= 2 && nibble <= 4);
        Double urgentAngle = null;
        if (Math.sin(angle) < -0.5 && me.y < 490) urgentAngle = facesRight ? 0.50 : Math.PI - 0.50;
        else if (me.y < 180) urgentAngle = facesRight ? 0.54 : Math.PI - 0.54;
        else if (b.maneuver == Maneuver.EVADE) urgentAngle = b.manEvadeAngle;
        else if (isNearGround(me.x, me.y, angle)) urgentAngle = facesRight ? 0.54 : Math.PI - 0.54;
        else if (me.y > 885 && Math.sin(angle) > 0.1) urgentAngle = facesRight ? -0.45 : -(Math.PI - 0.45);
        else if (steepClimb && me.orig.speed < 0x01A2) urgentAngle = facesRight ? 0.25 : Math.PI - 0.25;

        double rawTurn;
        boolean urgent = false;
        boolean forceSweep = false;
        boolean holdZero = false;

        if (urgentAngle != null) {
            urgent = true;
            if (Math.sin(urgentAngle) > 0.2 && me.orig.speed < 0x01C0
                    && ((facesRight && nibble == 5) || (!facesRight && nibble == 1))) {
                holdZero = true;
                rawTurn = 0;
            } else {
                rawTurn = rawHyst(wrapAngle(urgentAngle - angle), b.heldTurn);
            }
        } else {
            switch (b.maneuver) {
                case CLIMB_OUT:
                case HIGH_ZOOM: {
                    double dy = b.manTargetY - me.y;
                    if (dy > 30) {
                        if ((facesRight && nibble == 5) || (!facesRight && nibble == 1)) {
                            holdZero = true; rawTurn = 0;
                        } else if (facesRight) {
                            rawTurn = (nibble >= 2 && nibble <= 4) ? 1 : -1;
                        } else {
                            rawTurn = (nibble >= 2 && nibble <= 4) ? -1 : 1;
                        }
                    } else if (dy < -60) {
                        double des = facesRight ? -0.35 : -(Math.PI - 0.35);
                        rawTurn = rawHyst(wrapAngle(des - angle), b.heldTurn);
                    } else {
                        rawTurn = rawHyst(wrapAngle((facesRight ? 0 : Math.PI) - angle), b.heldTurn);
                    }
                    break;
                }
                case SWEEPING_TURN:
                    forceSweep = true;
                    rawTurn = b.manDir;
                    break;
                case CRUISE: {
                    double p = Math.max(-0.50, Math.min(0.50, (b.manTargetY - me.y) / 280.0));
                    double des = facesRight ? p : (p >= 0 ? Math.PI - p : -(Math.PI + p));
                    rawTurn = rawHyst(wrapAngle(des - angle), b.heldTurn);
                    break;
                }
                case PURSUE:
                default:
                    if (b.reactionCooldown > 0) {
                        rawTurn = b.heldTurn;
                    } else {
                        b.reactionCooldown = b.randInt(diff.reactLo, diff.reactHi);
                        double des = hasAim
                            ? directAngle + Math.sin(tick * 0.02 + b.aimPhase) * diff.aimDrift
                            : Math.atan2(b.preferredAltitude - me.y, facesRight ? 420 : -420);
                        rawTurn = rawHyst(wrapAngle(des - angle), b.heldTurn);
                    }
                    break;
            }
        }

        double turn;
        if (holdZero) {
            if (b.heldTurn != 0) b.reversalCooldown = Math.max(b.reversalCooldown, 3);
            b.heldTurn = 0; b.turnLock = 0; turn = 0;
        } else {
            turn = smoothTurn(rawTurn, urgent, forceSweep, b);
        }

        boolean safeState = b.maneuver != Maneuver.CLIMB_OUT && b.maneuver != Maneuver.EVADE;
        boolean canEngage = safeState && hasAim && targetAirborne && targetDist > 130 && targetDist < 740
            && Math.abs(aimErr) < (diff == Difficulty.ACE ? 0.30 : 0.28)
            && !(model.teamPlay && isTeammateInCone(me, model, targetDist, 0.24));

        boolean fire = false;
        if (b.burstRemaining > 0) {
            if (canEngage) {
                fire = true; b.burstRemaining--;
                if (b.burstRemaining == 0) b.fireCooldown = b.randInt(diff.fireLo, diff.fireHi);
            } else {
                b.burstRemaining = 0; b.fireCooldown = Math.max(b.fireCooldown, 14);
            }
        } else if (canEngage && b.fireCooldown == 0) {
            fire = true;
            int len = diff == Difficulty.ACE ? b.randInt(1, 3) : b.randInt(1, 2);
            b.burstRemaining = len - 1;
            if (b.burstRemaining == 0) b.fireCooldown = b.randInt(diff.fireLo, diff.fireHi);
        }

        return new CombatAndMatchModel.Input(turn, fire);
    }

    private void transitionManeuver(CombatAndMatchModel.Plane me, CombatAndMatchModel.Plane target, Brain b) {
        switch (b.maneuver) {
            case CLIMB_OUT:
                if (b.manTicksLeft == 0 || me.y >= b.manTargetY - 25) {
                    if (b.randDouble(0, 1) < b.zoomTendency) {
                        b.maneuver = Maneuver.HIGH_ZOOM; b.manTargetY = b.randDouble(680, 860); b.manTicksLeft = b.randInt(55, 95);
                    } else {
                        b.maneuver = Maneuver.CRUISE; b.manTargetY = b.randDouble(480, 800); b.manTicksLeft = b.randInt(25, 50);
                    }
                }
                break;
            case HIGH_ZOOM:
                if (b.manTicksLeft == 0 || me.y >= b.manTargetY - 20) {
                    if (target != null && b.randDouble(0, 1) < 0.72) {
                        b.maneuver = Maneuver.PURSUE; b.manTargetID = target.playerID; b.manTicksLeft = b.randInt(55, 110);
                    } else {
                        b.maneuver = Maneuver.SWEEPING_TURN; b.manDir = b.randInt(0, 1) == 0 ? -1 : 1; b.manTicksLeft = b.randInt(14, 26);
                    }
                }
                break;
            case EVADE:
                if (b.manTicksLeft == 0) {
                    double r = b.randDouble(0, 1);
                    if (r < b.zoomTendency) {
                        b.maneuver = Maneuver.HIGH_ZOOM; b.manTargetY = b.randDouble(680, 860); b.manTicksLeft = b.randInt(55, 95);
                    } else if (r < b.zoomTendency + 0.30) {
                        b.maneuver = Maneuver.CRUISE; b.manTargetY = b.randDouble(460, 800); b.manTicksLeft = b.randInt(25, 55);
                    } else {
                        b.maneuver = Maneuver.PURSUE; b.manTargetID = target != null ? target.playerID : null; b.manTicksLeft = b.randInt(50, 95);
                    }
                }
                break;
            case SWEEPING_TURN:
                if (b.manTicksLeft == 0) {
                    if (me.y < 520 && b.randDouble(0, 1) < b.zoomTendency + 0.15) {
                        b.maneuver = Maneuver.HIGH_ZOOM; b.manTargetY = b.randDouble(680, 860); b.manTicksLeft = b.randInt(55, 95);
                    } else if (b.randDouble(0, 1) < 0.65) {
                        b.maneuver = Maneuver.PURSUE; b.manTargetID = target != null ? target.playerID : null; b.manTicksLeft = b.randInt(55, 105);
                    } else {
                        b.maneuver = Maneuver.CRUISE; b.manTargetY = b.randDouble(460, 820); b.manTicksLeft = b.randInt(25, 55);
                    }
                }
                break;
            case CRUISE:
                if (b.manTicksLeft == 0) {
                    double r = b.randDouble(0, 1);
                    if (me.y < 500 && r < b.zoomTendency + 0.25) {
                        b.maneuver = Maneuver.HIGH_ZOOM; b.manTargetY = b.randDouble(680, 860); b.manTicksLeft = b.randInt(55, 95);
                    } else if (r < 0.22) {
                        b.maneuver = Maneuver.SWEEPING_TURN; b.manDir = b.randInt(0, 1) == 0 ? -1 : 1; b.manTicksLeft = b.randInt(14, 28);
                    } else {
                        b.maneuver = Maneuver.PURSUE; b.manTargetID = target != null ? target.playerID : null; b.manTicksLeft = b.randInt(55, 110);
                    }
                }
                break;
            case PURSUE:
                if (b.manTicksLeft == 0) {
                    double r = b.randDouble(0, 1);
                    if (r < b.zoomTendency) {
                        b.maneuver = Maneuver.HIGH_ZOOM; b.manTargetY = b.randDouble(680, 860); b.manTicksLeft = b.randInt(55, 100);
                    } else if (r < b.zoomTendency + 0.28) {
                        b.maneuver = Maneuver.SWEEPING_TURN; b.manDir = b.randInt(0, 1) == 0 ? -1 : 1; b.manTicksLeft = b.randInt(14, 28);
                    } else {
                        b.maneuver = Maneuver.CRUISE; b.manTargetY = b.randDouble(480, 820); b.manTicksLeft = b.randInt(25, 55);
                    }
                }
                break;
        }
    }

    private double smoothTurn(double desired, boolean urgent, boolean forceSweep, Brain b) {
        if (b.reversalCooldown > 0 && desired != 0 && desired != b.lastNonZeroTurn) {
            b.heldTurn = 0; return 0;
        }
        if (forceSweep) {
            if (b.heldTurn != 0 && desired != 0 && desired != b.heldTurn) {
                b.heldTurn = 0; b.reversalCooldown = 3; return 0;
            }
            b.heldTurn = desired;
            if (desired != 0) { b.lastNonZeroTurn = desired; b.turnLock = Math.max(b.turnLock, 6); }
            return desired;
        }
        if (b.heldTurn != 0 && b.turnLock > 0) return b.heldTurn;
        if (b.heldTurn == 0) {
            if (desired == 0) return 0;
            if (!urgent && b.straightLock > 0) return 0;
            if (b.lastNonZeroTurn != 0 && desired != b.lastNonZeroTurn && b.reversalCooldown > 0) return 0;
            b.heldTurn = desired; b.lastNonZeroTurn = desired;
            b.turnLock = urgent ? 6 : b.randInt(7, 13);
            return desired;
        }
        if (desired == 0) {
            b.heldTurn = 0; b.straightLock = b.randInt(10, 24);
            b.reversalCooldown = Math.max(b.reversalCooldown, 3);
            return 0;
        }
        if (desired != b.heldTurn) {
            b.heldTurn = 0; b.straightLock = Math.max(b.straightLock, 3);
            b.reversalCooldown = 3;
            return 0;
        }
        b.turnLock = urgent ? 6 : b.randInt(5, 9);
        return desired;
    }

    private double rawHyst(double err, double held) {
        double a = Math.abs(err);
        if (held == 0) return a <= 0.45 ? 0 : (err > 0 ? -1 : 1);
        return a <= 0.22 ? 0 : (err > 0 ? -1 : 1);
    }

    private Double computeAvoidance(CombatAndMatchModel.Plane me, CombatAndMatchModel model, boolean facesRight) {
        double bestScore = Double.MAX_VALUE;
        Double bestAngle = null;
        double climb = facesRight ? 0.56 : Math.PI - 0.56;
        double dive = facesRight ? -0.56 : -(Math.PI - 0.56);
        double level = facesRight ? 0.0 : Math.PI;

        for (CombatAndMatchModel.Plane o : model.planes) {
            if (o.playerID == me.playerID || !o.isAlive) continue;
            if (o.phase != CombatAndMatchModel.PlanePhase.FLYING && o.phase != CombatAndMatchModel.PlanePhase.RECOVERY) continue;
            double[] rel = wrappedVec(me.x, me.y, o.x, o.y);
            double curDist = Math.hypot(rel[0], rel[1]);
            double rvx = o.vx - me.vx, rvy = o.vy - me.vy;
            double rs2 = rvx * rvx + rvy * rvy;
            double t = rs2 > 1e-4 ? Math.max(0, Math.min(28, -((rel[0] * rvx + rel[1] * rvy) / rs2))) : 0;
            double cpa = Math.hypot(rel[0] + rvx * t, rel[1] + rvy * t);
            if (!(curDist < 185 || (t > 0 && t < 26 && cpa < 135))) continue;
            double score = Math.min(curDist, cpa);
            if (score >= bestScore) continue;
            bestScore = score;
            if (me.y < 290) {
                bestAngle = (me.y >= 185 && (rel[1] > 15 || (Math.abs(rel[1]) <= 15 && me.playerID % 2 != 0))) ? level : climb;
            } else if (me.y > 760) bestAngle = dive;
            else if (Math.abs(rel[1]) > 20) bestAngle = rel[1] < 0 ? climb : dive;
            else bestAngle = (me.playerID % 2 == 0) ? climb : dive;
        }

        for (CombatAndMatchModel.Balloon bal : model.balloons) {
            if (!bal.isAlive) continue;
            double[] rel = wrappedVec(me.x, me.y, bal.x, bal.y);
            double curDist = Math.hypot(rel[0], rel[1]);
            double rvx = bal.vx - me.vx, rvy = -me.vy;
            double rs2 = rvx * rvx + rvy * rvy;
            double t = rs2 > 1e-4 ? Math.max(0, Math.min(24, -((rel[0] * rvx + rel[1] * rvy) / rs2))) : 0;
            double cpa = Math.hypot(rel[0] + rvx * t, rel[1] + rvy * t);
            if (!(curDist < bal.radius + 145 || (t > 0 && t < 24 && cpa < bal.radius + 95))) continue;
            double score = Math.min(curDist, cpa);
            if (score >= bestScore) continue;
            bestScore = score;
            bestAngle = me.y < 320 ? climb : (me.y > 760 ? dive : (rel[1] <= 0 ? climb : dive));
        }
        return bestAngle;
    }

    private boolean isPlaneOverhead(CombatAndMatchModel.Plane me, CombatAndMatchModel model, double maxDist) {
        for (CombatAndMatchModel.Plane o : model.planes) {
            if (o.playerID == me.playerID || !o.isAlive) continue;
            if (o.phase != CombatAndMatchModel.PlanePhase.FLYING && o.phase != CombatAndMatchModel.PlanePhase.RECOVERY) continue;
            double[] v = wrappedVec(me.x, me.y, o.x, o.y);
            if (Math.hypot(v[0], v[1]) < maxDist) return true;
        }
        return false;
    }

    private CombatAndMatchModel.Plane selectTarget(CombatAndMatchModel.Plane me, CombatAndMatchModel model, Brain b) {
        int myTeam = CombatAndMatchModel.teamID(me.playerID);
        List<CombatAndMatchModel.Plane> enemies = new ArrayList<>();
        for (CombatAndMatchModel.Plane o : model.planes) {
            if (o.playerID == me.playerID || !o.isAlive) continue;
            if (model.teamPlay && CombatAndMatchModel.teamID(o.playerID) == myTeam) continue;
            enemies.add(o);
        }
        if (enemies.isEmpty()) return null;
        List<CombatAndMatchModel.Plane> pool = new ArrayList<>();
        for (CombatAndMatchModel.Plane o : enemies) {
            if (o.phase == CombatAndMatchModel.PlanePhase.FLYING || o.phase == CombatAndMatchModel.PlanePhase.RECOVERY) {
                pool.add(o);
            }
        }
        if (pool.isEmpty()) pool = enemies;
        if (b.maneuver == Maneuver.PURSUE && b.manTargetID != null) {
            for (CombatAndMatchModel.Plane o : pool) {
                if (o.playerID == b.manTargetID) return o;
            }
        }
        pool.sort(Comparator.comparingDouble(o -> {
            double[] v = wrappedVec(me.x, me.y, o.x, o.y);
            return Math.hypot(v[0], v[1]);
        }));
        if (pool.size() > 1 && b.randDouble(0, 1) < 0.25) return pool.get(1);
        return pool.get(0);
    }

    private CombatAndMatchModel.Balloon selectBalloonTarget(CombatAndMatchModel.Plane me, CombatAndMatchModel model) {
        CombatAndMatchModel.Balloon best = null;
        double bestScore = Double.MAX_VALUE;
        for (CombatAndMatchModel.Balloon bal : model.balloons) {
            if (!bal.isAlive) continue;
            double[] v = wrappedVec(me.x, me.y, bal.x, bal.y);
            double score = Math.hypot(v[0], v[1]) * (bal.isZeppelin ? 0.72 : 1.0);
            if (score < bestScore) { bestScore = score; best = bal; }
        }
        return best;
    }

    private boolean isTeammateInCone(CombatAndMatchModel.Plane me, CombatAndMatchModel model, double maxDist, double maxAngle) {
        int myTeam = CombatAndMatchModel.teamID(me.playerID);
        for (CombatAndMatchModel.Plane o : model.planes) {
            if (o.playerID == me.playerID || !o.isAlive) continue;
            if (CombatAndMatchModel.teamID(o.playerID) != myTeam) continue;
            double[] v = wrappedVec(me.x, me.y, o.x, o.y);
            if (Math.hypot(v[0], v[1]) < maxDist && Math.abs(wrapAngle(Math.atan2(v[1], v[0]) - me.angle)) < maxAngle) {
                return true;
            }
        }
        return false;
    }

    private boolean isNearGround(double x, double y, double angle) {
        if (y < 170) return true;
        if (y < 260 && Math.sin(angle) < 0.2) return true;
        if (y < 330 && Math.sin(angle) < -0.15) return true;
        if (y < 290 && Math.sin(angle) < 0.25) {
            for (double[] band : HANGAR_BANDS) {
                if (x >= band[0] - 150 && x <= band[1] + 150) return true;
            }
        }
        return false;
    }

    private static double[] wrappedVec(double ox, double oy, double dx, double dy) {
        double vx = dx - ox;
        if (vx > HALF_W) vx -= ARENA_W;
        else if (vx < -HALF_W) vx += ARENA_W;
        return new double[] { vx, dy - oy };
    }

    private static double wrapAngle(double a) {
        while (a <= -Math.PI) a += Math.PI * 2;
        while (a > Math.PI) a -= Math.PI * 2;
        return a;
    }
}
