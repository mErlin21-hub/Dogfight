package com.cleanroom.dogfighttv;

import android.app.Activity;
import android.content.Context;
import android.hardware.input.InputManager;
import android.os.Bundle;
import android.view.InputDevice;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;

/**
 * Fullscreen Google TV entry activity with live Bluetooth/USB gamepad hot-plug detection,
 * per-device multi-controller routing (up to 4 pads), and TV-remote fallback for Player 1.
 */
public final class MainActivity extends Activity implements InputManager.InputDeviceListener {
    private DogfightView gameView;
    private InputManager inputManager;
    private final boolean[] padBtnHeld = new boolean[4];
    private final boolean[] padTrigHeld = new boolean[4];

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
        refreshPadCount();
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

    private boolean isGamepad(InputDevice device) {
        if (device == null) return false;
        int src = device.getSources();
        return ((src & InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD)
            || ((src & InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK);
    }

    private void refreshPadCount() {
        int count = 0;
        for (int id : InputDevice.getDeviceIds()) {
            if (isGamepad(InputDevice.getDevice(id))) count++;
        }
        gameView.setConnectedPadCount(count);
    }

    @Override
    public void onInputDeviceAdded(int deviceId) { refreshPadCount(); }

    @Override
    public void onInputDeviceRemoved(int deviceId) {
        gameView.onDeviceDisconnected(deviceId);
        refreshPadCount();
    }

    @Override
    public void onInputDeviceChanged(int deviceId) { refreshPadCount(); }

    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        int code = event.getKeyCode();
        boolean down = event.getAction() == KeyEvent.ACTION_DOWN;
        boolean repeat = event.getRepeatCount() > 0;
        int devId = event.getDeviceId();
        boolean pad = isGamepad(event.getDevice());

        // Global start/pause/back handling
        if (down && !repeat) {
            if (code == KeyEvent.KEYCODE_BUTTON_START || code == KeyEvent.KEYCODE_MENU) {
                gameView.onStartOrPause();
                return true;
            }
            if (code == KeyEvent.KEYCODE_BACK || code == KeyEvent.KEYCODE_BUTTON_SELECT) {
                if (gameView.onBack()) return true;
                return super.dispatchKeyEvent(event);
            }
        }

        // Title & Lobby navigation
        if (gameView.screen == DogfightView.Screen.TITLE) {
            if (down && !repeat && (code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER
                    || code == KeyEvent.KEYCODE_BUTTON_A || code == KeyEvent.KEYCODE_BUTTON_B
                    || code == KeyEvent.KEYCODE_SPACE)) {
                if (pad && code == KeyEvent.KEYCODE_BUTTON_A) gameView.joinController(devId);
                else gameView.onLobbyActivate();
                return true;
            }
            return super.dispatchKeyEvent(event);
        }

        if (gameView.screen == DogfightView.Screen.LOBBY) {
            if (down && !repeat) {
                if (pad && code == KeyEvent.KEYCODE_BUTTON_A && gameView.seatForDevice(devId) < 0) {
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
                    case KeyEvent.KEYCODE_BUTTON_A:
                        gameView.onLobbyActivate();
                        return true;
                    default:
                        break;
                }
            }
            return super.dispatchKeyEvent(event);
        }

        // Live match finished -> OK/A returns to lobby
        if (gameView.paused) return true;
        if (down && !repeat && (code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER
                || code == KeyEvent.KEYCODE_BUTTON_A)) {
            if (gameView.onFinishedConfirm()) return true;
        }

        // Live gameplay: route per-gamepad deviceId, or TV remote fallback
        int seat = pad ? gameView.seatForDevice(devId) : -1;
        if (seat >= 0) {
            switch (code) {
                case KeyEvent.KEYCODE_DPAD_LEFT: gameView.deviceTurn[seat] = down ? -1 : 0; return true;
                case KeyEvent.KEYCODE_DPAD_RIGHT: gameView.deviceTurn[seat] = down ? 1 : 0; return true;
                case KeyEvent.KEYCODE_BUTTON_A:
                case KeyEvent.KEYCODE_BUTTON_B:
                case KeyEvent.KEYCODE_BUTTON_X:
                case KeyEvent.KEYCODE_BUTTON_R1:
                case KeyEvent.KEYCODE_BUTTON_R2:
                    padBtnHeld[seat] = down;
                    gameView.deviceAction[seat] = padBtnHeld[seat] || padTrigHeld[seat];
                    return true;
                default:
                    break;
            }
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
        if ((event.getSource() & InputDevice.SOURCE_JOYSTICK) != InputDevice.SOURCE_JOYSTICK
                || event.getAction() != MotionEvent.ACTION_MOVE) {
            return super.dispatchGenericMotionEvent(event);
        }
        int seat = gameView.seatForDevice(event.getDeviceId());
        if (seat < 0) return super.dispatchGenericMotionEvent(event);

        float stickX = event.getAxisValue(MotionEvent.AXIS_X);
        float hatX = event.getAxisValue(MotionEvent.AXIS_HAT_X);
        float turn = Math.abs(stickX) > 0.22f ? stickX : (Math.abs(hatX) > 0.22f ? hatX : 0f);
        gameView.deviceTurn[seat] = turn;

        float rTrig = Math.max(event.getAxisValue(MotionEvent.AXIS_RTRIGGER), event.getAxisValue(MotionEvent.AXIS_GAS));
        padTrigHeld[seat] = rTrig > 0.35f;
        gameView.deviceAction[seat] = padBtnHeld[seat] || padTrigHeld[seat];
        return true;
    }

    @Override
    protected void onResume() {
        super.onResume();
        hideSystemUI();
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
