# Development and testing

`brightness.ahk` contains the hotkeys, DDC/CI access, window, and on-screen brightness indicator. Monitor reads and writes use the physical-monitor APIs in `dxva2.dll`. The interface draws into a GDI+ bitmap. The layout function supplies the rectangles used for drawing and mouse hit-testing at each display scale.

Slider drags update the displayed value immediately and batch rapid writes to the monitor. The editable settings use native Windows controls. An unread monitor value appears as a dash.

## Run the unit tests

Run the suite from PowerShell in the repository folder.

```powershell
.\tests\run-tests.ps1
```

The suite loads the app with `MC_TEST` set and exercises layout, hit-testing, settings, rendering, and popup behavior without writing to a monitor.

To refresh the README image, generate a rendering with the test fixture’s sample values, then copy it into the documentation.

```powershell
.\tests\run-tests.ps1 snap
Copy-Item .\tests\render.png .\docs\screenshot.png
```

## Hands-on checks

`tests\ui-sim.ahk` drives the running app and changes physical monitor settings. Use the same checkout for the test and the app and back up the monitor first. Test a drag outside a track, arrow repeats, mouse-wheel adjustments, and opening and dismissing each test screen. Check the numeric inputs and slider hit areas at several Windows display scales, such as 100%, 125%, and 150%.

`tests\final-check.ahk` exercises the window and brightness indicator. `tests\flicker-probe.ahk` and `tests\redraw-timing.ahk` help diagnose drawing problems. Test captures stay under `tests\` and are ignored by Git.

## Report a display issue

Include your Windows version, the control you used, what you expected, and what the display did. For a monitor that does not respond, say whether DDC/CI is enabled and whether `.\tools\ddc.ps1 get` can read the affected control. Before posting screenshots or logs, remove local paths and device identifiers. Keep your monitor profile and calibration backups local.
