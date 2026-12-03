# Monitor Control dark redesign — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the grey native-control Monitor Control window with a dark, GDI+-drawn window matching approved layout A, without changing any behaviour.

**Architecture:** The whole client area is drawn into one off-screen GDI+ bitmap shown in a single Picture control; a layout function returns named rectangles that both the renderer and the mouse hit-test use. Mouse messages on that control drive the existing value functions (`QueueValue`, `NudgeValue`, `SetBrightness`, …). The three settings number boxes stay real Edit controls, dark-coloured.

**Tech Stack:** AutoHotkey v2.0.33 (`%LOCALAPPDATA%\Programs\AutoHotkey\v2\AutoHotkey64.exe`), gdiplus.dll / dwmapi.dll via DllCall. No third-party libraries.

**Spec:** [`monitor-control-redesign-design.md`](monitor-control-redesign-design.md)

## Global Constraints

- Script: `C:\Program Files\BrightnessHotkeys\brightness.ahk` stays the one runnable file; nothing to install.
- No change to hotkeys, DDC/CI functions (`GetPhysicalMonitors`, `ReadVcp`, `ReadOne`, `WriteVcps`, `DestroyMonitors`), settings.ini format, test-screen behaviour, popup placement/stacking/fade.
- Window opens instantly (built at startup, as today); slider writes still go through `QueueValue` → 60 ms `FlushPending`.
- Layout units are 96-DPI pixels multiplied by `S := A_ScreenDPI / 96` (user is at 144 DPI, S = 1.5). Window client ≈ 400 × 640 units.
- Colours: window `1C1C1C`, panel `282828`, panel border `323232`, panel radius 6, track `4A4A4A`, accent `4FC3F7`, red `EF6B6B`, green `6BD88A`, blue `5AA8FF`, flat button `3A3A3A`, outline button border `444444`, text `E6E6E6`, secondary text `A8A8A8`, dark-on-accent text `0D2430`. Font Segoe UI; readouts 24 px semibold.
- Brightness readout is the number only (no %); Night/Day pills read `Night 30%` / `Day 70%`.
- Unknown value (not yet read) displays `–`.
- No git repo: instead of commits, `brightness.ahk.bak` is the rollback point (Task 1).

## Review Focus

1. **150 % scaling** — knobs, text and click areas must line up exactly at S = 1.5 (user's real setting). → Task 2 test `Layout_scales`, Task 3 pixel tests run at S = 1.5.
2. **Drag past the track ends / release outside the window** — value clamps to 0/100 and the drag ends. → Task 2 test `SliderValueAt_clamps`; Task 5 uses SetCapture/ReleaseCapture.
3. **Monitor not answering (DDC/CI off)** — values stay `–`; ◀ ▶ and wheel do nothing on an unknown value instead of throwing (today `NudgeValue` errors on a missing `gVals` entry). → Task 2 test `Nudged_unknown`.
4. **Empty or out-of-range settings boxes** — Save shows the existing message and saves nothing. → Task 2 test `ValidSettings`.
5. **Brightness hotkey while the window is open** — readout, slider and active pill update at once. → Task 6 manual check.

---

### Task 1: Rollback copy and testable startup

**Files:**
- Create: `C:\Program Files\BrightnessHotkeys\brightness.ahk.bak` (copy of current script)
- Modify: `C:\Program Files\BrightnessHotkeys\brightness.ahk:24-48` (startup code)
- Create: `C:\Program Files\BrightnessHotkeys\tests\mc-tests.ahk`

**Interfaces:**
- Produces: `Startup()` — runs everything that used to be top-level after the constants (settings file creation, tray, `BuildWindow`, `PlaceWindow`, `show` arg, first refresh). Top level calls it only when `MC_TEST` is not set.
- Produces (tests file): `Check(name, cond)` and `Eq(name, got, want)` — record pass/fail; at the end print `N passed, M failed` to stdout via `FileAppend(…, "*")` and `ExitApp(M ? 1 : 0)`.

- [ ] **Step 1:** Copy `brightness.ahk` to `brightness.ahk.bak`. Check: both files exist with identical size.
- [ ] **Step 2:** Write `tests\mc-tests.ahk`: `global MC_TEST := true`, `#Include ..\brightness.ahk`, the two helpers, one test `Eq("FmtVal_unknown", FmtVal(-1), "–")`, then the summary line.
- [ ] **Step 3:** Run `& "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe" /ErrorStdOut "C:\Program Files\BrightnessHotkeys\tests\mc-tests.ahk" | Out-String`. Expected: error that `FmtVal` is not defined.
- [ ] **Step 4:** Move startup into `Startup()` with the `if !IsSet(MC_TEST)` guard (global `NIGHT/DAY/STEP` reads stay top-level; the `if !FileExist(SETTINGS_FILE) WriteSettings()` moves into `Startup`). Add `FmtVal(v) => v < 0 ? "–" : String(v)`.
- [ ] **Step 5:** Run the Step 3 command. Expected: `1 passed, 0 failed`, exit code 0, and no Monitor Control window appears.
- [ ] **Step 6:** Launch `brightness.ahk` normally; Ctrl+Alt+C opens the old window and Ctrl+Alt+Up changes brightness. (Behaviour unchanged so far.)

### Task 2: Layout and pure helpers

**Files:**
- Modify: `brightness.ahk` (new section `; ---------- Layout ----------`)
- Test: `tests\mc-tests.ahk`

**Interfaces:**
- Produces: `THEME` — Map of the Global Constraints colours as `0xAARRGGBB` integers (keys: `win, panel, border, track, accent, red, green, blue, btn, outline, text, dim, onAccent`).
- Produces: `Layout(S)` → Map of id → `{x, y, w, h}` in real pixels. Ids: `winW`, `winH` (plain numbers), `pnlPicture`, `pnlColour`, `pnlSettings`, `pillNight`, `pillDay`, `readout10`, `readout12`, `nudgeL10`, `track10`, `nudgeR10`, `nudgeL12`, `track12`, `nudgeR12`, `track16`, `track18`, `track1A`, `val16`, `val18`, `val1A`, `segGrey`, `segWhite`, `segBlack`, `segOff`, `btnUndo`, `btnFactory`, `btnOriginal`, `edNight`, `edDay`, `edStep`, `switchStart`, `btnSave`. Track suffix = VCP code in hex.
- Produces: `SliderValueAt(x, track)` → Integer 0–100 (rounded, clamped).
- Produces: `HitTest(L, x, y)` → id string of the clickable rect containing the point, else `""` (panels and readouts are not clickable; tracks count with ±8·S vertical slack).
- Produces: `ActivePreset(level, night, day)` → `"night"`, `"day"` or `""`.
- Produces: `Nudged(v, d)` → `-1` if `v < 0`, else `Max(0, Min(100, v + d))`.
- Produces: `ValidSettings(n, d, s)` → true only if all are integers, `0 ≤ n,d ≤ 100`, `1 ≤ s ≤ 50` (same rule as today's `SaveSettings`).

- [ ] **Step 1: Write the failing tests** in `mc-tests.ahk`:
  - `Layout_order`: at S = 1, `track10.y < track12.y`, `pnlPicture.y < pnlColour.y < pnlSettings.y`, readout10 and the pills are on the Brightness line (`pillNight.y < track10.y`).
  - `Layout_fits`: every rect lies within `0..winW` × `0..winH`; `winW = 400`, `380 ≤ winH ≤ 680` at S = 1.
  - `Layout_scales`: `Layout(1.5)["track10"].w = Round(Layout(1)["track10"].w * 1.5)` (±1).
  - `SliderValueAt`: track `{x:100, w:200}` → x 100 → 0, x 200 → 50, x 300 → 100.
  - `SliderValueAt_clamps`: x 20 → 0, x 900 → 100.
  - `HitTest`: centre of `pillDay` → `"pillDay"`; centre of `track16` and 6 px above it → `"track16"`; centre of `pnlColour`'s caption area → `""`.
  - `ActivePreset`: (30,30,70) → "night"; (70,30,70) → "day"; (50,30,70) → "".
  - `Nudged_unknown`: Nudged(-1, 1) = -1; Nudged(100, 1) = 100; Nudged(0, -1) = 0; Nudged(47, 1) = 48.
  - `ValidSettings`: ("30","70","5") true; ("", "70", "5") false; ("30","101","5") false; ("30","70","0") false.
- [ ] **Step 2:** Run the test command (Task 1 Step 3). Expected: failures for the undefined functions.
- [ ] **Step 3:** Implement the functions. Positions follow the spec's layout A top to bottom; 10-unit outer margin, 14-unit panel padding, 8-unit gap between panels, 30-unit slider rows.
- [ ] **Step 4:** Run the tests. Expected: all pass, `0 failed`.

### Task 3: GDI+ renderer

**Files:**
- Modify: `brightness.ahk` (new section `; ---------- Drawing ----------`)
- Test: `tests\mc-tests.ahk`

**Interfaces:**
- Consumes: `THEME`, `Layout(S)`, `FmtVal`, `ActivePreset`.
- Produces: `GdipInit()` (once; keeps the token), `RenderUI(L, st)` → HBITMAP of size `winW × winH`. `st` is a Map: `vals` (code → value, may be missing), `hover` (id or ""), `pressed` (id or ""), `test` ("grey"/"white"/"black"/""), `startOn` (bool), `saved` (bool), `night`, `day`.
- Draws: panels (rounded rect fill + border), captions `Picture` / `Colour` / `Settings` / `Test screen`, labels, readouts (`FmtVal`), pills (accent fill when `ActivePreset` matches), tracks (track colour, filled to value in accent or channel colour, round knob of radius 7·S with a 4·S `3A3A3A` ring; no fill/knob when value unknown), nudge arrows, segmented test-screen row (active segment accent; `Off` active when `test = ""`), outline buttons, the switch (accent when on, `4A4A4A` when off), Save (`Saved ✓` when `saved`), the `%` labels after the number boxes. Hover = +12 lightness on buttons/pills/segments; pressed = −12. Anti-aliasing on (`GdipSetSmoothingMode` 4, `GdipSetTextRenderingHint` 5).

- [ ] **Step 1: Write the failing tests** (render at S = 1.5 with `vals` = {0x10: 30, 0x12: 50, 0x16: 47}; read pixels with `GdipCreateBitmapFromHBITMAP` + `GdipBitmapGetPixel`, compare RGB within ±8 per channel):
  - `Render_size`: bitmap width/height = `winW`/`winH`.
  - `Render_brightFill`: pixel at track10 x + 15 % of width, vertical centre = accent; at 80 % = track colour.
  - `Render_redFill`: track16 at 20 % = red.
  - `Render_unknown`: with `vals` lacking 0x18, track18 at 20 % = track colour (no fill).
  - `Render_pill`: centre-left of `pillNight` (not on text) = accent (30 = night); `pillDay` = `3A3A3A`.
  - `Render_bg`: pixel (2, 2) = window colour; a point inside `pnlColour` away from content = panel colour.
- [ ] **Step 2:** Run tests. Expected: renderer tests fail (undefined).
- [ ] **Step 3:** Implement `GdipInit` and `RenderUI` with small helpers (`FillRound`, `FillCircle`, `DrawTextIn(rect, text, sizePx, colour, bold, align)`), drawing into a `GdipCreateBitmapFromScan0` bitmap, returning `GdipCreateHBITMAPFromBitmap` (free the GDI+ objects each render).
- [ ] **Step 4:** Run tests. Expected: all pass.
- [ ] **Step 5:** Add a dev hook to the test file: when run with argument `snap`, save `RenderUI` output to `tests\render.png` (`GdipSaveImageToFile`, PNG encoder). Look at the PNG and compare with the approved mockup (layout A, `70` without %).

### Task 4: New window built around the drawing

**Files:**
- Modify: `brightness.ahk` — replace `BuildWindow`, `AddHeader`, `AddRow`, `ShowValue`, `QueueValue` label update, `SaveSettings` "Saved" text, `CloseWindow`/Escape wiring; remove `gSliders`, `gLabels`, `gBtnNight`, `gBtnDay`, `gChkStart`, `gSaved` and the bottom Close button.

**Interfaces:**
- Consumes: `Layout`, `RenderUI`, `GdipInit`, `ValidSettings`.
- Produces: `gL` (current layout), `gUI` (the `st` Map), `gCanvas` (Picture control), `Redraw()` — renders and sets the bitmap with `STM_SETIMAGE` (0x172, IMAGE_BITMAP), deleting the previous HBITMAP.
- Produces: `ShowValue(code, v)` and `QueueValue(code, v)` keep their signatures; they now update `gVals` and call `Redraw()`. `SetBrightness` checks `gWin` instead of `gSliders.Has(0x10)`.

- [ ] **Step 1:** `BuildWindow()`: `Gui("+AlwaysOnTop -DPIScale", "Monitor Control")`, `BackColor 1C1C1C`, margins 0; Picture control `x0 y0 w{winW} h{winH} +0x100` (SS_NOTIFY) as `gCanvas`; three Edit controls `Number Limit3/Limit3/Limit2` at `edNight/edDay/edStep` rects, font Segoe UI 10 white; dark title bar via `DwmSetWindowAttribute(hwnd, 20, 1)` and caption colour `DwmSetWindowAttribute(hwnd, 35, 0x001C1C1C)` (COLORREF = BGR); `OnMessage(0x133 WM_CTLCOLOREDIT)` returning a `1F1F1F` brush with text `FFFFFF` for those edits. `GdipInit()`, initial `Redraw()`.
- [ ] **Step 2:** `SaveSettings()` uses `ValidSettings`; on success sets `gUI["saved"] := true`, redraws, and clears it after 2500 ms; `gUI["night"]/["day"]` take the new values so pills relabel.
- [ ] **Step 3:** `OpenWindow()` resets `gUI["startOn"]` from the startup shortcut and edit values as today, then redraws. `ShowTestScreen`/`HideTestScreen` set `gUI["test"]` and redraw.
- [ ] **Step 4:** Run the unit tests (still all pass). Launch the script, press Ctrl+Alt+C. Check with a screenshot: dark title bar, three panels in the approved order, real values after ~0.5 s, edits dark with white text, nothing clipped at 150 %.

### Task 5: Mouse interaction

**Files:**
- Modify: `brightness.ahk` (new section `; ---------- Mouse ----------`)

**Interfaces:**
- Consumes: `HitTest`, `SliderValueAt`, `Nudged`, `QueueValue`, `SetBrightness`, `ApplyValues`, `RestoreOriginal`, `ShowTestScreen`, `HideTestScreen`, `SaveSettings`, `Redraw`.
- Produces: `NudgeValue(code, d)` rewritten on `Nudged` (no-op when result is -1).

- [ ] **Step 1:** `OnMessage` for WM_LBUTTONDOWN 0x201, WM_MOUSEMOVE 0x200, WM_LBUTTONUP 0x202, WM_MOUSEWHEEL 0x20A, WM_MOUSELEAVE 0x2A3, filtered to `gCanvas.Hwnd` (wheel: by cursor position over the window). Coordinates from lParam (signed 16-bit).
- [ ] **Step 2:** Track press: `SetCapture`, set value from `SliderValueAt`, keep dragging on move, `ReleaseCapture` on up. Press on nudge: one step, then repeat after 400 ms every 60 ms until release. Press on a button/pill/segment/switch: show pressed state; act on release only if still over the same id. Actions: pills → `SetBrightness(NIGHT|DAY)`; segments → `ShowTestScreen("808080"|"FFFFFF"|"000000")` / `HideTestScreen()`; Undo → `ApplyValues(gOpenVals)`; Factory → `ApplyValues(FACTORY_6500K)`; Original → `RestoreOriginal()`; switch → toggle `gUI["startOn"]`; Save → `SaveSettings()` (reads `gUI["startOn"]` instead of the checkbox).
- [ ] **Step 3:** Hover: on move, update `gUI["hover"]` and redraw only when it changes; `TrackMouseEvent` (TME_LEAVE) so leaving clears it. Wheel over a track: `NudgeValue(code, ±1)`.
- [ ] **Step 4:** Manual check (with the monitor on): drag each of the five sliders end to end and past both ends (stops at 0/100, monitor follows); release outside the window ends the drag; hold ▶ on Contrast (repeats); wheel on Blue (±1); Night/Day pills (brightness jumps, active pill swaps); Grey/White/Black/Off (test screen, highlighted segment, Esc closes test screen then window); Undo/Factory/Original; switch + Save (startup shortcut created/removed, `Saved ✓` for ~2.5 s); empty Step box + Save → message, nothing saved.

### Task 6: Matching popup and final check

**Files:**
- Modify: `brightness.ahk` — `ShowPopup` creation block (lines ~394-401 today).

- [ ] **Step 1:** Popup background `282828`, bar colour `4FC3F7` on `4A4A4A`; rounded corners via `DwmSetWindowAttribute(hwnd, 33, 2)` (DWMWCP_ROUND). Everything else in `ShowPopup` unchanged.
- [ ] **Step 2:** Run unit tests: all pass.
- [ ] **Step 3:** Final manual checks: popup has rounded corners and sits above the open window; Ctrl+Alt+Up/Down/B with the window open moves the slider, readout and active pill at once; with the window closed the popup still appears; tray click and Ctrl+Alt+C toggle the window; reopening is instant; window position remembered.
- [ ] **Step 4:** Restart the script from the Startup shortcut / Desktop "Monitor Control" shortcut to confirm both still work. Leave `brightness.ahk.bak` in place.
