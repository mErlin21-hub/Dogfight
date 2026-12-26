package com.cleanroom.dogfighttv;

import android.app.Activity;
import android.content.Context;
import android.hardware.input.InputManager;
import android.os.Bundle;
import android.util.Log;
import android.util.SparseBooleanArray;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;

/**
 * Fullscreen Google TV entry activity with live Bluetooth/USB gamepad hot-plug detection,
 * per-device multi-controller routing (up to 4 pads), PS5 DualSense / DualShock Generic.kl
 * remapping, and TV-remote fallback for Player 1.
 */
public final class MainActivity extends Activity implements InputManager.InputDeviceListener {
    private static final String TAG = "DogfightTV";
    private static final long LOBBY_NAV_REPEAT_MS = 190L;

    private DogfightView gameView;
    private InputManager inputManager;
    private final int[] padBtnMask = new int[4];
    private final boolean[] padTrigHeld = new boolean[4];
    private final SparseBooleanArray knownDeviceCache = new SparseBooleanArray();
    private final SparseBooleanArray realPadCache = new SparseBooleanArray();
    private final SparseBooleanArray genericSonyCache = new SparseBooleanArray();
    private int lastNavX = 0;
    private int lastNavY = 0;
    private long lastNavTimeMs = 0L;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        hideSystemUI();

        gameView = new DogfightView(this);
        setContentView(gameView);

        inputManager = (InputManager) getSystemService(Context.INPUT_SERVICE);
        if (inputManager != null) {
            inputManager.registerInputDeviceListener(this, null);
        }
        refreshPads();
    }

    private void hideSystemUI() {
        getWindow().getDecorView().setSystemUiVisibility(
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            | View.SYSTEM_UI_FLAG_FULLSCREEN
            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
            | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
        );
    }

    private void cacheDevice(int deviceId, InputDevice device) {
        boolean real = isRealGamepadUncached(device);
        boolean sony = real && isGenericSonyPadUncached(device);
        knownDeviceCache.put(deviceId, true);
        realPadCache.put(deviceId, real);
        genericSonyCache.put(deviceId, sony);
    }

    private boolean isRealGamepadCached(int devId, InputDevice dev) {
        if (!knownDeviceCache.get(devId, false)) {
            cacheDevice(devId, dev);
        }
        return realPadCache.get(devId, false);
    }

    private boolean isGenericSonyCached(int devId) {
        return genericSonyCache.get(devId, false);
    }

    private boolean isRealGamepadUncached(InputDevice device) {
        if (device == null || device.isVirtual()) return false;
        String name = device.getName();
        String lower = name != null ? name.toLowerCase(Locale.US) : "";
        if (lower.contains("virtual") || lower.contains("tpv_")
                || lower.contains("phlrc") || lower.contains("mtk")) {
            return false;
        }
        int src = device.getSources();
        boolean hasPad = (src & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD;
        boolean hasJoy = (src & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK;
        return (hasPad && hasJoy) || (device.isExternal() && hasPad);
    }

    private boolean isGenericSonyPadUncached(InputDevice device) {
        if (device == null) return false;
        String name = device.getName();
        String lower = name != null ? name.toLowerCase(Locale.US) : "";
        boolean sonyName = lower.contains("dualsense")
            || lower.contains("dualshock")
            || lower.contains("wireless controller");
        if (!sonyName) return false;
        boolean[] hasC = device.hasKeys(KeyEvent.KEYCODE_BUTTON_C);
        return hasC.length > 0 && hasC[0];
    }

    private boolean isConfirmButton(int code, boolean genericSony) {
        return genericSony
            ? (code == KeyEvent.KEYCODE_BUTTON_B || code == KeyEvent.KEYCODE_BUTTON_A)
            : (code == KeyEvent.KEYCODE_BUTTON_A);
    }

    private boolean isBackButton(int code, boolean genericSony) {
        return genericSony
            ? (code == KeyEvent.KEYCODE_BUTTON_C || code == KeyEvent.KEYCODE_BUTTON_L2)
            : (code == KeyEvent.KEYCODE_BUTTON_B || code == KeyEvent.KEYCODE_BUTTON_SELECT);
    }

    private boolean isStartButton(int code, boolean genericSony) {
        return genericSony
            ? (code == KeyEvent.KEYCODE_BUTTON_R2 || code == KeyEvent.KEYCODE_BUTTON_START)
            : (code == KeyEvent.KEYCODE_BUTTON_START);
    }

    private int fireButtonBit(int code, boolean genericSony) {
        if (genericSony) {
            switch (code) {
                case KeyEvent.KEYCODE_BUTTON_B:  return 1 << 0; // Cross
                case KeyEvent.KEYCODE_BUTTON_A:  return 1 << 1; // Square
                case KeyEvent.KEYCODE_BUTTON_X:  return 1 << 2; // Triangle
                case KeyEvent.KEYCODE_BUTTON_Z:  return 1 << 3; // R1
                case KeyEvent.KEYCODE_BUTTON_R1: return 1 << 4; // R2 digital
                default: return 0;
            }
        }
        switch (code) {
            case KeyEvent.KEYCODE_BUTTON_A:  return 1 << 0;
            case KeyEvent.KEYCODE_BUTTON_B:  return 1 << 1;
            case KeyEvent.KEYCODE_BUTTON_X:  return 1 << 2;
            case KeyEvent.KEYCODE_BUTTON_R1: return 1 << 3;
            case KeyEvent.KEYCODE_BUTTON_R2: return 1 << 4;
            default: return 0;
        }
    }

    private void refreshPads() {
        knownDeviceCache.clear();
        realPadCache.clear();
        genericSonyCache.clear();
        List<Integer> found = new ArrayList<>();
        for (int id : InputDevice.getDeviceIds()) {
            InputDevice dev = InputDevice.getDevice(id);
            cacheDevice(id, dev);
            if (realPadCache.get(id, false)) {
                found.add(id);
            }
        }
        Collections.sort(found);
        int[] ids = new int[found.size()];
        StringBuilder sb = new StringBuilder("refreshPads count=").append(found.size());
        for (int i = 0; i < found.size(); i++) {
            int id = found.get(i);
            ids[i] = id;
            InputDevice dev = InputDevice.getDevice(id);
            boolean hasC = false;
            if (dev != null) {
                boolean[] res = dev.hasKeys(KeyEvent.KEYCODE_BUTTON_C);
                hasC = res.length > 0 && res[0];
            }
            sb.append(" [id=").append(id)
              .append(" name='").append(dev != null ? dev.getName() : "null")
              .append("' hasC=").append(hasC)
              .append(" genericSony=").append(isGenericSonyCached(id)).append(']');
        }
        Log.i(TAG, sb.toString());
        gameView.setConnectedPads(ids);
    }

    @Override
    public void onInputDeviceAdded(int deviceId) { refreshPads(); }

    @Override
    public void onInputDeviceRemoved(int deviceId) {
        int seat = gameView.seatForDevice(deviceId);
        if (seat >= 0) {
            padBtnMask[seat] = 0;
            padTrigHeld[seat] = false;
        }
        gameView.onDeviceDisconnected(deviceId);
        refreshPads();
    }

    @Override
    public void onInputDeviceChanged(int deviceId) { refreshPads(); }

    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        int code = event.getKeyCode();
        boolean down = event.getAction() == KeyEvent.ACTION_DOWN;
        boolean repeat = event.getRepeatCount() > 0;
        int devId = event.getDeviceId();
        boolean pad = knownDeviceCache.get(devId, false)
            ? realPadCache.get(devId, false)
            : isRealGamepadCached(devId, event.getDevice());
        boolean genericSony = pad && isGenericSonyCached(devId);

        // Global start/pause/back handling
        if (down && !repeat) {
            if (code == KeyEvent.KEYCODE_MENU
                    || (pad && isStartButton(code, genericSony))
                    || (!pad && code == KeyEvent.KEYCODE_BUTTON_START)) {
                gameView.onStartOrPause();
                return true;
            }
            if (code == KeyEvent.KEYCODE_BACK) {
                if (gameView.onBack()) return true;
                return super.dispatchKeyEvent(event);
            }
            if (pad && isBackButton(code, genericSony) && !gameView.isInActiveFlight()) {
                if (gameView.onBack()) return true;
                return true;
            }
        }

        // Title screen navigation
        if (gameView.screen == DogfightView.Screen.TITLE) {
            if (down && !repeat && (code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER
                    || code == KeyEvent.KEYCODE_SPACE
                    || (pad && isConfirmButton(code, genericSony)))) {
                if (pad) gameView.joinController(devId);
                else gameView.onLobbyActivate();
                return true;
            }
            return pad || super.dispatchKeyEvent(event);
        }

        // Lobby navigation
        if (gameView.screen == DogfightView.Screen.LOBBY) {
            if (down && !repeat) {
                if (pad && isConfirmButton(code, genericSony) && gameView.seatForDevice(devId) < 0) {
                    gameView.joinController(devId);
                    return true;
                }
                switch (code) {
                    case KeyEvent.KEYCODE_DPAD_UP: gameView.onLobbyMove(-1); return true;
                    case KeyEvent.KEYCODE_DPAD_DOWN: gameView.onLobbyMove(1); return true;
                    case KeyEvent.KEYCODE_DPAD_LEFT: gameView.onLobbyCycleSide(-1); return true;
                    case KeyEvent.KEYCODE_DPAD_RIGHT: gameView.onLobbyCycleSide(1); return true;
                    case KeyEvent.KEYCODE_DPAD_CENTER:
                    case KeyEvent.KEYCODE_ENTER:
                    case KeyEvent.KEYCODE_SPACE:
                        gameView.onLobbyActivate();
                        return true;
                    default:
                        if (pad && isConfirmButton(code, genericSony)) {
                            gameView.onLobbyActivate();
                            return true;
                        }
                        break;
                }
            }
            return pad || super.dispatchKeyEvent(event);
        }

        // Pause screen
        if (gameView.paused) return pad || true;

        // Match finished -> OK / confirm returns to lobby
        if (down && !repeat && (code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER
                || code == KeyEvent.KEYCODE_SPACE
                || (pad && isConfirmButton(code, genericSony)))) {
            if (gameView.onFinishedConfirm()) return true;
        }

        // Live gameplay: route per-gamepad deviceId, or TV remote fallback
        if (pad) {
            int seat = gameView.seatForDevice(devId);
            if (seat >= 0) {
                if (code == KeyEvent.KEYCODE_DPAD_LEFT) {
                    gameView.deviceTurn[seat] = down ? -1 : 0;
                    return true;
                }
                if (code == KeyEvent.KEYCODE_DPAD_RIGHT) {
                    gameView.deviceTurn[seat] = down ? 1 : 0;
                    return true;
                }
                int bit = fireButtonBit(code, genericSony);
                if (bit != 0) {
                    if (down) padBtnMask[seat] |= bit;
                    else padBtnMask[seat] &= ~bit;
                    gameView.deviceAction[seat] = (padBtnMask[seat] != 0) || padTrigHeld[seat];
                    return true;
                }
            }
            // Consume unhandled gamepad keys during flight so Android never treats Circle/B as Back.
            return true;
        } else {
            switch (code) {
                case KeyEvent.KEYCODE_DPAD_LEFT:
                case KeyEvent.KEYCODE_A:
                    gameView.remoteTurn = down ? -1 : 0; return true;
                case KeyEvent.KEYCODE_DPAD_RIGHT:
                case KeyEvent.KEYCODE_D:
                    gameView.remoteTurn = down ? 1 : 0; return true;
                case KeyEvent.KEYCODE_DPAD_CENTER:
                case KeyEvent.KEYCODE_ENTER:
                case KeyEvent.KEYCODE_DPAD_UP:
                case KeyEvent.KEYCODE_W:
                case KeyEvent.KEYCODE_SPACE:
                    gameView.remoteAction = down; return true;
                default:
                    break;
            }
        }
        return super.dispatchKeyEvent(event);
    }

    @Override
    public boolean dispatchGenericMotionEvent(MotionEvent event) {
        if (event.getAction() != MotionEvent.ACTION_MOVE) {
            return super.dispatchGenericMotionEvent(event);
        }
        int devId = event.getDeviceId();
        boolean pad = knownDeviceCache.get(devId, false)
            ? realPadCache.get(devId, false)
            : isRealGamepadCached(devId, event.getDevice());
        if (!pad) {
            return super.dispatchGenericMotionEvent(event);
        }

        float stickX = event.getAxisValue(MotionEvent.AXIS_X);
        float stickY = event.getAxisValue(MotionEvent.AXIS_Y);
        float hatX = event.getAxisValue(MotionEvent.AXIS_HAT_X);
        float hatY = event.getAxisValue(MotionEvent.AXIS_HAT_Y);

        if (gameView.screen == DogfightView.Screen.LOBBY) {
            float ax = Math.abs(hatX) > 0.5f ? hatX : stickX;
            float ay = Math.abs(hatY) > 0.5f ? hatY : stickY;
            int nx = ax > 0.55f ? 1 : (ax < -0.55f ? -1 : 0);
            int ny = ay > 0.55f ? 1 : (ay < -0.55f ? -1 : 0);
            long now = android.os.SystemClock.uptimeMillis();

            if (ny != 0 && (ny != lastNavY || now - lastNavTimeMs >= LOBBY_NAV_REPEAT_MS)) {
                gameView.onLobbyMove(ny);
                lastNavY = ny;
                lastNavTimeMs = now;
            } else if (ny == 0) {
                lastNavY = 0;
            }

            if (ny == 0 && nx != 0 && (nx != lastNavX || now - lastNavTimeMs >= LOBBY_NAV_REPEAT_MS)) {
                gameView.onLobbyCycleSide(nx);
                lastNavX = nx;
                lastNavTimeMs = now;
            } else if (nx == 0) {
                lastNavX = 0;
            }
            return true;
        }

        if (gameView.screen == DogfightView.Screen.TITLE) {
            return true;
        }

        int seat = gameView.seatForDevice(devId);
        if (seat < 0) return true;

        float turn = Math.abs(stickX) > 0.22f ? stickX : (Math.abs(hatX) > 0.22f ? hatX : 0f);
        gameView.deviceTurn[seat] = turn;

        if (isGenericSonyCached(devId)) {
            padTrigHeld[seat] = event.getAxisValue(MotionEvent.AXIS_RY) > 0.35f;
        } else {
            float rTrig = Math.max(event.getAxisValue(MotionEvent.AXIS_RTRIGGER),
                event.getAxisValue(MotionEvent.AXIS_GAS));
            padTrigHeld[seat] = rTrig > 0.35f;
        }
        gameView.deviceAction[seat] = (padBtnMask[seat] != 0) || padTrigHeld[seat];
        return true;
    }

    @Override
    protected void onResume() {
        super.onResume();
        hideSystemUI();
        refreshPads();
        gameView.onActivityResume();
    }

    @Override
    protected void onPause() {
        super.onPause();
        gameView.onActivityPause();
    }

    @Override
    protected void onDestroy() {
        if (inputManager != null) inputManager.unregisterInputDeviceListener(this);
        gameView.onActivityDestroy();
        super.onDestroy();
    }
}
