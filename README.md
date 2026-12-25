# Monitor Control

Adjust an external monitor’s brightness from the keyboard on Windows. The app sends commands over the display cable using DDC/CI. Open the control window for contrast, colour gains, test screens, and day and night presets.

![Monitor Control window with picture, colour, and settings controls](docs/screenshot.png)

## Install

You need Windows 10 or 11, AutoHotkey v2, and an external monitor with DDC/CI enabled in its on-screen menu. The installer can install AutoHotkey if needed.

1. On the repository page, use **Code → Download ZIP** and extract it, or use **Code → HTTPS** to copy the URL and clone the repository.
2. Open PowerShell in the folder containing `install.ps1` and run the installer.

   ```powershell
   .\install.ps1 -InstallAutoHotkey
   ```

The installer copies the app to `%ProgramFiles%\BrightnessHotkeys`, creates Desktop, Start menu and Startup shortcuts, and launches it. It also saves the settings the monitor reports on first install so the **Original** button can restore them later. Use `-InstallDir` to choose a dedicated application folder.

## Controls

| Action | Control |
| --- | --- |
| Raise or lower brightness | `Ctrl+Alt+Up` or `Ctrl+Alt+Down` |
| Switch between Night and Day | `Ctrl+Alt+B` |
| Turn the screen off | `Ctrl+Alt+P`, or the red **Turn screen off** bar in the window |
| Turn the screen back on | Any key or mouse movement |
| Open or close the control window | `Ctrl+Alt+C` or click the tray icon |
| Adjust a slider | Drag, scroll over it, or press and hold an arrow |
| Inspect the display for tint | Choose a grey, white, or black test screen |
| Dismiss a test screen or close the window | `Esc` |

Brightness starts with a 5% step, a 30% Night preset and a 70% Day preset. Change those values in **Settings**, then click **Save**. The **Start with Windows** switch also takes effect when you save.

Turning the screen off uses Windows’ own display-off signal, so it affects every display and the PC keeps running. After clicking the bar, let go of the mouse: the screen turns off once there has been no input for a second.

With several displays connected, brightness and contrast adjustments go to all displays that accept the command. The window reads the first physical monitor. RGB adjustments, **Factory 6500K**, and **Original** target that display.

## Calibrate colour

Brightness and contrast work with the settings the monitor already exposes. If your display requires a particular mode for RGB adjustments, an optional local profile can select it when the window opens. You can also record the gains for your display’s factory 6500 K preset. [Set up a monitor profile](docs/monitor-profile.md)

- **Undo changes** sends the first monitor’s opening contrast value to all displays and restores its opening RGB values on that monitor.
- **Factory 6500K** applies the three gains you recorded for that monitor.
- **Original** restores the settings saved during installation.

The [calibration patterns](tools/calibration-patterns.html) open in a browser. Press `F` for full screen to check shadow detail, white clipping, gamma, or grey balance.

## Troubleshooting

- **The monitor does not respond.** Enable DDC/CI in its on-screen menu. Run `.\tools\ddc.ps1 get` in the project folder to see which settings the monitor reports.
- **RGB changes have no effect.** Some picture modes lock the gain controls. Select a writable colour mode on the monitor, then record it in the local profile if you want the app to select it automatically.
- **The screen comes straight back on after turning it off.** Any input wakes it, including a small mouse movement. Let go of the mouse and try again.
- **The built-in laptop display does not appear.** Use Windows’ built-in brightness controls for that panel.

To uninstall, run `.\uninstall.ps1` from the project folder. If you chose a custom installation folder, pass the same `-InstallDir`. Uninstalling removes that folder, including its local settings, profile and original backup. Copy any files you want to keep before uninstalling.

[Development and testing](docs/development.md) · [MIT license](LICENSE)
