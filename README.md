# Monitor Control

Keyboard brightness control and a small dark control panel for an **external monitor on Windows** — the kind Windows can't dim on its own.

It talks to the monitor directly over the display cable using **DDC/CI** (the same channel the monitor's own buttons use), so brightness, contrast and colour change on the monitor itself, not as a software overlay.

![Monitor Control window](docs/screenshot.png)

## Features

- **Brightness hotkeys** with an on-screen bubble showing the level
  - `Ctrl+Alt+Up` / `Ctrl+Alt+Down` — step brightness up/down (default 5%)
  - `Ctrl+Alt+B` — flip between a Night and a Day preset (default 30% / 70%)
- **Monitor Control window** (`Ctrl+Alt+C`, one click on the tray icon, or the Desktop / Start menu shortcut)
  - Brightness and contrast sliders, Night/Day buttons
  - Red / green / blue gain sliders for colour calibration
  - Full-screen grey / white / black test screens to judge tint
  - Undo changes, Factory 6500K and Original (restores the settings you had before installing)
  - Settings: Night, Day, Step and Start with Windows
- **Bubble stays visible**: it moves above other apps' pop-ups (Telegram, Windows notifications) and above the window when it's open
- Opens instantly, sharp at any display scaling (100–150%+), starts with Windows
- One AutoHotkey script, no other dependencies

## Requirements

- Windows 10 or 11 (dark title bar and rounded corners need Windows 11)
- [AutoHotkey v2](https://www.autohotkey.com/) (`winget install AutoHotkey.AutoHotkey`, or let the installer do it)
- A monitor with **DDC/CI turned on** in its on-screen menu (most monitors support it; some ship with it off)

## Install

```powershell
git clone https://github.com/killerwaz/monitor-control.git
cd monitor-control
.\install.ps1 -InstallAutoHotkey
```

The installer:

1. Finds AutoHotkey v2 (and installs it with `-InstallAutoHotkey` if missing).
2. Copies `brightness.ahk` to `C:\Program Files\BrightnessHotkeys` (asks for admin once; your account gets Modify rights on that folder so settings save without admin).
3. Saves your monitor's current settings to `monitor-settings-original.json` — the **Original** button puts these back.
4. Creates shortcuts: Startup (runs at login), Desktop and Start menu (**Monitor Control**).
5. Starts the app.

Use `-InstallDir <folder>` to install somewhere else. If PowerShell blocks the script, run it with `powershell -ExecutionPolicy Bypass -File .\install.ps1`.

To remove it: `.\uninstall.ps1` (your monitor keeps its current settings).

## Usage

| Action | How |
|---|---|
| Brightness up / down | `Ctrl+Alt+Up` / `Ctrl+Alt+Down` |
| Night ⇄ Day preset | `Ctrl+Alt+B` (from in between, goes to the preset further away) |
| Open / close the window | `Ctrl+Alt+C`, one click on the tray icon, or the **Monitor Control** shortcut |
| Fine-tune a slider | Drag it, click ◀ ▶ (hold to repeat), or use the mouse wheel over it |
| Close a test screen / the window | `Esc` (first the test screen, then the window) |

Settings (Night, Day, Step) are saved to `settings.ini` next to the script when you click **Save**. To change the hotkeys themselves, edit the lines at the top of `brightness.ahk` and choose **Reload Script** from the tray menu.

## Adapting it to your monitor

Two values near the top of `brightness.ahk` were measured on a Koorui G2721P and may differ on yours:

| Setting | Meaning | How to find yours |
|---|---|---|
| `COLOUR_PRESET := 12` | The monitor's colour mode that accepts red/green/blue gain changes (MCCS VCP 0x14 value; 12 = "User 2" here) | Try `tools\ddc.ps1 set 0x14 <value>` then `tools\ddc.ps1 set 0x16 40` and see which mode keeps the gain |
| `FACTORY_6500K := Map(0x16, 49, 0x18, 48, 0x1A, 45)` | Red/green/blue gains of the factory 6500K preset | Select 6500K (`tools\ddc.ps1 set 0x14 5`), then `tools\ddc.ps1 get` |

Brightness, contrast, the hotkeys, the bubble and the test screens work on any DDC/CI monitor without changes.

## Tools

- **`tools\ddc.ps1`** — read and write monitor settings from PowerShell:
  ```powershell
  .\tools\ddc.ps1 get                    # list brightness, contrast, colour preset, gains...
  .\tools\ddc.ps1 set 0x10 60            # brightness 60
  .\tools\ddc.ps1 backup my-monitor.json # save all calibration settings
  .\tools\ddc.ps1 restore my-monitor.json
  ```
- **`tools\calibration-patterns.html`** — full-screen test patterns for visual calibration: black level, white clipping, gamma 2.2, grey balance, plain white and 50% grey. Open it in a browser, press `F` for full screen.

## Development

The app is a single AutoHotkey v2 script; the window is drawn with GDI+ into one bitmap, and DDC/CI calls go through `dxva2.dll`.

```powershell
.\tests\run-tests.ps1        # unit tests: layout, hit-testing, helpers, renderer pixels, popup (no monitor writes)
.\tests\run-tests.ps1 snap   # also saves tests\render.png
```

Other scripts in `tests\` are hands-on checks against the running app (`ui-sim.ahk` drives the window with simulated mouse input and reads the monitor back, restoring it afterwards; `final-check.ahk`, `flicker-probe.ahk`, `redraw-timing.ahk`). The unit tests include `brightness.ahk` with `MC_TEST` set, so the app doesn't start.

Design notes and the history of how it was built are in [`docs/`](docs/).

## Troubleshooting

- **"Monitor not responding (DDC/CI off?)"** — turn on DDC/CI in the monitor's on-screen menu. Some monitors also block it in certain picture modes.
- **Colour sliders do nothing** — your monitor's user colour mode may not be `12`; see [Adapting it to your monitor](#adapting-it-to-your-monitor).
- **Several monitors** — the hotkeys change all of them; the window reads values from the first one.
- **Laptop screens** — the built-in panel isn't controlled over DDC/CI; use Windows' own brightness keys for it.

## Layout

```
brightness.ahk          the app
install.ps1             installer (copies the app, backs up monitor settings, creates shortcuts)
uninstall.ps1
tests/                  unit tests and hands-on checks
tools/                  ddc.ps1 (DDC/CI from PowerShell), calibration-patterns.html
docs/                   design notes, redesign spec and plan, screenshot
```

## License

[MIT](LICENSE)
