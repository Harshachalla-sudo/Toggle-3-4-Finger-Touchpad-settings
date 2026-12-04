# Touchpad Gesture Toggle

A tiny program that turns the **3-finger and 4-finger touchpad gestures ON or OFF** each time you run it — applied instantly, **no reboot or sign-out needed**.

## Files

| File | Purpose |
|---|---|
| `Toggle Touchpad Gestures.bat` | Double-click this to toggle gestures |
| `Toggle-TouchpadGestures.ps1`  | The actual program (PowerShell) |
| `README.md`                    | This file |

## How to use

1. Double-click **`Toggle Touchpad Gestures.bat`**.
2. Accept the UAC (administrator) prompt — it is needed to restart the touchpad driver for a moment.
3. That's it. A window shows the new state and closes after a few seconds.

- Run once → gestures **OFF** (if they were ON)
- Run again → gestures **ON** (if they were OFF)

### Extra switches (optional, from a terminal)

```powershell
powershell -ExecutionPolicy Bypass -File .\Toggle-TouchpadGestures.ps1 -Status   # only show current state
powershell -ExecutionPolicy Bypass -File .\Toggle-TouchpadGestures.ps1 -DryRun   # preview, changes nothing
```

## What exactly gets toggled

All six 3-/4-finger gesture switches in
`HKCU\Software\Microsoft\Windows\CurrentVersion\PrecisionTouchPad`:

- `ThreeFingerSlideEnabled`, `ThreeFingerTapEnabled`, `ThreeFingerFlickEnabled`
- `FourFingerSlideEnabled`, `FourFingerTapEnabled`, `FourFingerFlickEnabled`

**OFF** = all of them set to `0` (no 3/4-finger gestures at all).
**ON** = your exact custom mapping is restored:

| Gesture | Action |
|---|---|
| 3-finger tap | Custom action → **Windows key** |
| 4-finger swipe up | **Volume up** |
| 4-finger swipe down | **Volume down** |
| 4-finger tap | **Notification center** |

Your custom action parameters (`CustomThreeFingerTap`, `CustomThreeFingerTapKeyParams`, `FourFingerUp/Down/Left/Right`) are **never modified**, so your mapping always survives the toggle.

## How it works

1. It saves the current gesture values to `HKCU\Software\TouchpadGestureToggle` before turning them off.
2. It flips the six registry values above (ON ↔ OFF).
3. It applies the change immediately — **no reboot or sign-out needed** — by restarting the touchpad devices (`ACPI/HID MSFT0001`), the `TextInputManagementService` service, and the `RuntimeBroker`/`sihost` shell brokers (they restart on their own). That combination is what makes Windows re-read the gesture settings. Takes a few seconds; the taskbar may flicker briefly.

## Notes & troubleshooting

- To change *what* a gesture does, use **Settings → Bluetooth & devices → Touchpad** while gestures are **ON**, then run the toggle once (OFF→ON cycle not needed — the next time it turns OFF it saves your new mapping).
- Don't leave gestures OFF while reconfiguring them in Settings — turning ON restores the saved mapping from before the OFF.
- If the change doesn't seem to apply (rare), sign out and back in once, then use the toggle normally again.
- Works on any laptop with a **Windows Precision Touchpad** (yours is one — `ACPI\MSFT0001`).
