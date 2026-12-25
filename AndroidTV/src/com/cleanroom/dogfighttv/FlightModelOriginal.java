package com.cleanroom.dogfighttv;

/**
 * Exact 1:1 Java port of FlightModelOriginal.swift — authentic 1994 50 Hz fixed-point physics,
 * 12-heading table, zero-drag shallow climbs, forgiving hitboxes, and 3 symmetric maps.
 */
public final class FlightModelOriginal {
    public enum Mode {
        INACTIVE,
        PRELAUNCH,
        RUNWAY,
        FLIGHT,
        RECOVERY,
        EXPLODING
    }

    public enum ArenaMap {
        AIRFIELD("CLASSIC AIRFIELD"),
        CANYON("TWIN PEAKS CANYON"),
        CARRIER("OPEN SEA CARRIER");

        public final String label;

        ArenaMap(String label) {
            this.label = label;
        }

        public ArenaMap next() {
            ArenaMap[] all = values();
            return all[(ordinal() + 1) % all.length];
        }
    }

    public static final class Input {
        public final int turnControl;
        public final boolean thrustPressed;

        public Input(int turnControl, boolean thrustPressed) {
            this.turnControl = turnControl;
            this.thrustPressed = thrustPressed;
        }
    }

    public static final class Rect {
        public final int minX, maxX, minY, maxY;

        public Rect(int minX, int maxX, int minY, int maxY) {
            this.minX = minX;
            this.maxX = maxX;
            this.minY = minY;
            this.maxY = maxY;
        }
    }

    public static final class Projectile {
        public int x, y, vx, vy;

        public Projectile(int x, int y, int vx, int vy) {
            this.x = x;
            this.y = y;
            this.vx = vx;
            this.vy = vy;
        }
    }

    public static final class State {
        public int x, y, speed, vx, vy;
        public int heading; // unsigned 0..255
        public int turnInput;
        public boolean fireLatch;
        public int counter;
        public int collisionWord;
        public Mode mode;
        public int livesRemaining;

        public State(int x, int y, int speed, int vx, int vy, int heading,
                     int turnInput, boolean fireLatch, int counter,
                     int collisionWord, Mode mode, int livesRemaining) {
            this.x = x;
            this.y = y;
            this.speed = speed;
            this.vx = vx;
            this.vy = vy;
            this.heading = heading & 0xFF;
            this.turnInput = turnInput;
            this.fireLatch = fireLatch;
            this.counter = counter;
            this.collisionWord = collisionWord;
            this.mode = mode;
            this.livesRemaining = livesRemaining;
        }

        public State copy() {
            return new State(x, y, speed, vx, vy, heading, turnInput, fireLatch, counter, collisionWord, mode, livesRemaining);
        }
    }

    public static final class StepResult {
        public final State state;
        public final boolean enteredStallRecovery;
        public final boolean enteredExplosion;
        public final Projectile projectile;

        public StepResult(State state, boolean enteredStallRecovery, boolean enteredExplosion, Projectile projectile) {
            this.state = state;
            this.enteredStallRecovery = enteredStallRecovery;
            this.enteredExplosion = enteredExplosion;
            this.projectile = projectile;
        }
    }

    public static final int WORLD_X_MIN = 0x3700;
    public static final int WORLD_X_MAX = 0xDF00;
    public static final int WORLD_X_SPAN = 0xA800;
    public static final int WORLD_Y_MIN = 0x1200;
    public static final int WORLD_Y_MAX = 0x8600;
    public static final int SCREEN_WIDTH_PIXELS = 336;
    public static final int SCREEN_HEIGHT_PIXELS = 256;
    public static final double ARENA_WIDTH = 1920.0;
    public static final double ARENA_Y_MIN = 90.0;
    public static final double ARENA_Y_MAX = 990.0;
    public static final int PROJECTILE_HORIZONTAL_LIMIT = 0xA780;
    public static final int PROJECTILE_VERTICAL_LIMIT = 0x6F80;
    public static final int PLANE_SPRITE_HALF_EXTENT_FIXED = 6 << 7;

    private static final Rect[] HANGAR_BOUNDS = new Rect[] {
        new Rect(0, 12 << 7, 227 << 7, 238 << 7),
        new Rect(156 << 7, 180 << 7, 227 << 7, 238 << 7),
        new Rect(324 << 7, 336 << 7, 227 << 7, 238 << 7)
    };

    private static final Rect[] CANYON_OBSTACLE_BOUNDS = new Rect[] {
        new Rect(0, 12 << 7, 216 << 7, 238 << 7),
        new Rect(156 << 7, 180 << 7, 216 << 7, 238 << 7),
        new Rect(324 << 7, 336 << 7, 216 << 7, 238 << 7)
    };

    private static final Rect[] CARRIER_OBSTACLE_BOUNDS = new Rect[] {};

    private static final int[] COLLISION_WORDS = new int[] { 0x0E22, 0x3244, 0x5488, 0x6910 };
    private static final int[] PLAYFIELD1_BITS = new int[] { 0x0002, 0x0004, 0x0008, 0x0010 };

    private static final int[][] HEADING_TABLE = new int[][] {
        { -8, 0 }, { -7, -4 }, { -4, -7 }, { 0, -8 },
        { 4, -7 }, { 7, -4 }, { 8, 0 }, { 7, 4 },
        { 4, 7 }, { 0, 8 }, { -4, 7 }, { -7, 4 }
    };

    private static final int[] TURN_DELTA_TABLE = new int[] { 0, 0, -1, -3, -1, 0, 0, 0, 1, 3, 1, 0 };

    public ArenaMap map = ArenaMap.AIRFIELD;

    public static Rect[] obstacleBounds(ArenaMap map) {
        switch (map) {
            case CANYON:
                return CANYON_OBSTACLE_BOUNDS;
            case CARRIER:
                return CARRIER_OBSTACLE_BOUNDS;
            case AIRFIELD:
            default:
                return HANGAR_BOUNDS;
        }
    }

    public static int collisionWord(int playerID) {
        return COLLISION_WORDS[Math.abs(playerID) % COLLISION_WORDS.length];
    }

    public static int playfield1CollisionBit(int playerID) {
        return PLAYFIELD1_BITS[Math.abs(playerID) % PLAYFIELD1_BITS.length];
    }

    public static State runwayState(int playerID, int livesRemaining) {
        int[] startX = new int[] { 0x4300, 0x7E80, 0x9700, 0xD280 };
        int[] startH = new int[] { 0x68, 0x08, 0x68, 0x08 };
        int idx = Math.abs(playerID) % 4;
        return new State(
            startX[idx], WORLD_Y_MAX, 0, 0, 0, startH[idx],
            0, false, 0, collisionWord(playerID), Mode.PRELAUNCH, livesRemaining
        );
    }

    public int wrapWorldX(int x) {
        int wrapped = x;
        while (wrapped < WORLD_X_MIN) wrapped += WORLD_X_SPAN;
        while (wrapped >= WORLD_X_MAX) wrapped -= WORLD_X_SPAN;
        return wrapped;
    }

    public boolean overlapsObstacle(State state) {
        int centerX = wrapWorldX(state.x) - WORLD_X_MIN;
        int centerY = state.y - WORLD_Y_MIN;
        int half = PLANE_SPRITE_HALF_EXTENT_FIXED;
        int minX = centerX - half;
        int maxX = centerX + half;
        int minY = centerY - half;
        int maxY = centerY + half;
        for (Rect r : obstacleBounds(map)) {
            if (minX < r.maxX && maxX > r.minX && minY < r.maxY && maxY > r.minY) {
                return true;
            }
        }
        return false;
    }

    public Projectile stepProjectile(Projectile p, int windFixedX) {
        int nx = p.x + p.vx + windFixedX;
        int ny = p.y + p.vy;
        if (nx <= 0 || nx >= PROJECTILE_HORIZONTAL_LIMIT || ny < 0 || ny >= PROJECTILE_VERTICAL_LIMIT) {
            return null;
        }
        return new Projectile(nx, ny, p.vx, p.vy);
    }

    public StepResult step(State state, Input input, int envMask) {
        State next = state.copy();
        boolean enteredRecovery = false;
        boolean enteredExplosion = false;
        Projectile proj = null;

        next.turnInput = normalizedTurn(input.turnControl);
        next.fireLatch = input.thrustPressed;

        switch (next.mode) {
            case INACTIVE:
                break;
            case PRELAUNCH:
                if (next.fireLatch) {
                    next.mode = Mode.RUNWAY;
                    next.speed = 0;
                }
                break;
            case RUNWAY:
                if (next.turnInput == 0) {
                    next.speed = Math.min(next.speed + 0x0005, 0x0300);
                    computeVelocity(next);
                    next.x += next.vx;
                    next.y += next.vy;
                    if (collisionTriggered(0x001E, next, envMask)) {
                        enterExploding(next);
                        enteredExplosion = true;
                    }
                } else {
                    next.speed = Math.min(next.speed, 0x0180);
                    next.mode = Mode.FLIGHT;
                    proj = updateFlight(next, envMask);
                    enteredRecovery = next.mode == Mode.RECOVERY;
                    enteredExplosion = next.mode == Mode.EXPLODING;
                }
                break;
            case FLIGHT:
                proj = updateFlight(next, envMask);
                enteredRecovery = next.mode == Mode.RECOVERY;
                enteredExplosion = next.mode == Mode.EXPLODING;
                break;
            case RECOVERY:
                proj = updateRecovery(next, envMask);
                enteredExplosion = next.mode == Mode.EXPLODING;
                break;
            case EXPLODING:
                updateExploding(next);
                break;
        }
        return new StepResult(next, enteredRecovery, enteredExplosion, proj);
    }

    private Projectile updateFlight(State s, int envMask) {
        updateHeading(s);
        int nibble = headingNibble(s.heading);
        s.speed += TURN_DELTA_TABLE[nibble];
        Projectile proj = spawnProjectileIfNeeded(s);
        s.speed = Math.min(s.speed, 0x0300);
        computeVelocity(s);
        s.x += s.vx;
        s.y += s.vy;

        if (collisionTriggered(0x7E1E, s, envMask)) {
            enterExploding(s);
            return proj;
        }
        if (s.y < 0x1600) {
            s.speed = 0x0180;
            computeVelocity(s);
            s.vy = 0;
            s.mode = Mode.RECOVERY;
            return proj;
        }
        if (s.speed < 0x0180) {
            s.mode = Mode.RECOVERY;
        }
        return proj;
    }

    private Projectile updateRecovery(State s, int envMask) {
        updateHeading(s);
        Projectile proj = spawnProjectileIfNeeded(s);
        s.x += s.vx;
        s.vy += 1;
        s.y += s.vy;

        if (collisionTriggered(0x7E1E, s, envMask)) {
            enterExploding(s);
            return proj;
        }
        if (s.y < 0x1600 && s.vy < 0) {
            s.vy = 0;
        }
        if (headingNibble(s.heading) == 9 && s.vy * 2 >= 0x0180) {
            s.speed = s.vy * 2;
            s.mode = Mode.FLIGHT;
        }
        return proj;
    }

    private void updateExploding(State s) {
        int signedHeading = (byte) s.heading - 8;
        if (signedHeading >= 0) {
            s.heading = signedHeading & 0xFF;
            return;
        }
        s.heading = 0x7F;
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

    private void updateHeading(State s) {
        int angle = (s.heading + s.turnInput) & 0xFF;
        int nibble = angle >> 4;
        if (nibble == 0x0F) {
            angle = (angle - 0x40) & 0xFF;
        } else if (nibble == 0x0C) {
            angle = (angle + 0x40) & 0xFF;
        }
        nibble = angle >> 4;
        if (nibble >= HEADING_TABLE.length) {
            angle &= 0x3F;
        }
        s.heading = angle;
    }

    private void computeVelocity(State s) {
        int[] vec = HEADING_TABLE[headingNibble(s.heading)];
        s.vx = (s.speed * vec[0]) >> 4;
        s.vy = (s.speed * vec[1]) >> 4;
    }

    private Projectile spawnProjectileIfNeeded(State s) {
        if (s.counter > 0) {
            s.counter -= 1;
            return null;
        }
        if (!s.fireLatch) return null;
        int[] vec = HEADING_TABLE[headingNibble(s.heading)];
        s.counter = 0x20;
        int pvx = (0x0400 * vec[0]) >> 4;
        int pvy = (0x0400 * vec[1]) >> 4;
        int noseX = 0x00C0 * vec[0];
        int noseY = 0x00C0 * vec[1];
        int px = wrapWorldX(s.x) - WORLD_X_MIN + noseX;
        int py = s.y - WORLD_Y_MIN + noseY;
        if (px <= 0 || px >= PROJECTILE_HORIZONTAL_LIMIT || py < 0 || py >= PROJECTILE_VERTICAL_LIMIT) {
            return null;
        }
        return new Projectile(px, py, pvx, pvy);
    }

    private boolean collisionTriggered(int testMask, State s, int envMask) {
        if ((testMask & envMask & s.collisionWord) != 0) return true;
        return s.y > 0x8600;
    }

    private void enterExploding(State s) {
        s.mode = Mode.EXPLODING;
        s.counter = 4;
        s.heading = 0x7F;
    }

    private int normalizedTurn(int value) {
        if (value <= -2) return -4;
        if (value >= 2) return 4;
        return 0;
    }

    public static int headingNibble(int heading) {
        int raw = (heading & 0xFF) >> 4;
        return Math.max(0, Math.min(HEADING_TABLE.length - 1, raw));
    }

    public double[] toArenaPosition(int worldX, int worldY) {
        double xRange = WORLD_X_MAX - WORLD_X_MIN;
        double yRange = WORLD_Y_MAX - WORLD_Y_MIN;
        double arenaYRange = ARENA_Y_MAX - ARENA_Y_MIN;
        double xScale = ARENA_WIDTH / xRange;
        double yScale = arenaYRange / yRange;
        double mx = wrappedProjectionX(worldX, xScale);
        double ny = clamp((worldY - WORLD_Y_MIN) * yScale, 0, arenaYRange);
        double my = clamp(ARENA_Y_MAX - ny, ARENA_Y_MIN, ARENA_Y_MAX);
        return new double[] { mx, my };
    }

    public double[] toArenaVelocity(int vx, int vy) {
        double xScale = ARENA_WIDTH / (WORLD_X_MAX - WORLD_X_MIN);
        double yScale = (ARENA_Y_MAX - ARENA_Y_MIN) / (WORLD_Y_MAX - WORLD_Y_MIN);
        return new double[] { vx * xScale, -vy * yScale };
    }

    public double[] toProjectilePosition(Projectile p) {
        double xRange = WORLD_X_MAX - WORLD_X_MIN;
        double yRange = WORLD_Y_MAX - WORLD_Y_MIN;
        double arenaYRange = ARENA_Y_MAX - ARENA_Y_MIN;
        double xScale = ARENA_WIDTH / xRange;
        double yScale = arenaYRange / yRange;
        double mx = wrappedProjectionX((double) p.x + WORLD_X_MIN, xScale);
        double ny = clamp(p.y * yScale, 0, arenaYRange);
        double my = clamp(ARENA_Y_MAX - ny, ARENA_Y_MIN, ARENA_Y_MAX);
        return new double[] { mx, my };
    }

    public double[] toProjectileVelocity(Projectile p) {
        double xScale = ARENA_WIDTH / (WORLD_X_MAX - WORLD_X_MIN);
        double yScale = (ARENA_Y_MAX - ARENA_Y_MIN) / (WORLD_Y_MAX - WORLD_Y_MIN);
        return new double[] { p.vx * xScale * 50.0, -p.vy * yScale * 50.0 };
    }

    public static double flightAngle(int heading) {
        int[] v = HEADING_TABLE[headingNibble(heading)];
        return Math.atan2(-v[1], v[0]);
    }

    private double wrappedProjectionX(double worldX, double xScale) {
        if (worldX >= WORLD_X_MIN && worldX <= WORLD_X_MAX) {
            return (worldX - WORLD_X_MIN) * xScale;
        }
        double range = WORLD_X_MAX - WORLD_X_MIN;
        double wrapped = (worldX - WORLD_X_MIN) % range;
        if (wrapped < 0) wrapped += range;
        return wrapped * xScale;
    }

    private static double clamp(double v, double lo, double hi) {
        return Math.max(lo, Math.min(hi, v));
    }
}
