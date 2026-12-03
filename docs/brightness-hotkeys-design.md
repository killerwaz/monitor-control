# Brightness hotkeys — design (approved 2026-12-01)

## Intent
Control the brightness of the external monitor (Koorui G2721P on a desktop PC) from the keyboard, without opening the monitor's on-screen menu.

## Behaviour
- Ctrl+Alt+Up / Ctrl+Alt+Down: brightness +5% / -5%, clamped to 0–100.
- Ctrl+Alt+B: flip between presets 30% (night) and 70% (day). If current is in between, go to the preset further away.
- After each change: small "Brightness N%" popup bottom-right, fades after ~1s.
- Script lives at C:\Program Files\BrightnessHotkeys\brightness.ahk (user has Modify rights on that folder).
- Runs at login (Startup folder shortcut), tray icon for reload/exit.
- Presets, step size and keys are settings at the top of the script.

## Colour panel (added 2026-12-01)
- Ctrl+Alt+C (or tray menu) opens a panel: red/green/blue gain and contrast sliders with ◄ ► one-step buttons, live over DDC/CI.
- Switches the monitor to colour preset User 2 (VCP 0x14 = 12), the only mode that accepts gain writes on the Koorui G2721P.
- Test screens (grey/white/black) fill the monitor behind the panel; Esc closes the test screen, then the panel.
- Undo changes (values at open), Factory 6500K (49/48/45), Original (monitor-settings-original.json next to the script).
- Visual calibration so far: black 2, white 253, gamma 2.2; panel is backlight-clouded (hardware). Gains left at 47/48/45.

## Monitor Control window (replaces the colour panel)
- One window: Brightness (slider, Night/Day buttons), Colour (as above), Settings (Night/Day/Step, Start with Windows, Save).
- Opens via one click on the tray icon, Desktop and Start menu "Monitor Control" shortcuts (script + `show` argument), or Ctrl+Alt+C.
- Night/Day/Step stored in settings.ini next to the script; hotkeys themselves stay in the script.
- Brightness popup only appears while the window is closed.

## Approaches considered
- **AutoHotkey v2 + dxva2.dll DDC/CI (chosen):** fast, small, fully customisable, readable script.
- Twinkle Tray: no code, but less control over toggle logic and popup.
- PowerShell only: no install, but ~0.5s lag per key press.

## Constraints
- Desktop with external monitor: WMI brightness unavailable; must use DDC/CI over the cable.
- DDC/CI must be enabled in the monitor's own menu.

## Non-goals
Multiple monitors, scheduled day/night switching, contrast control.
