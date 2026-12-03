# Monitor Control window — dark redesign (design, 2026-12-03)

## Intent
Make the Monitor Control window look polished and modern, in the style of MSI Afterburner (shown by the user as the reference): dark panels, flat sliders with a coloured fill and a round knob, big value readouts, toggle switch, flat buttons. Today it is a tall stack of default grey Windows controls that doesn't match the already-dark brightness popup.

What it does does not change: same controls, same hotkeys, same DDC/CI behaviour, same settings.ini.

## Goals
- Look close to the approved mockup (layout A, stacked panels, below).
- Stay one self-contained `brightness.ahk`, nothing to install, window still opens instantly.
- Crisp at any Windows display scaling (100 / 125 / 150 %).

## Non-goals
- No change to hotkeys, brightness popup behaviour, DDC/CI code, settings file, test screens' behaviour.
- No Impeccable, no web/HTML UI.
- No keyboard Tab-focus navigation for the drawn sliders and buttons (mouse only, like today in practice).
- No copying MSI branding, logo or icons — only the general style.

## Anti-goals (failure even if it works)
- Window opens noticeably slower than today.
- Dragging a slider feels laggy or floods the monitor with writes (the 60 ms batching stays).
- Blurry or mis-sized drawing at non-100 % scaling.
- Any existing feature lost.

## Approaches considered
- **A. Plain AHK building blocks** (coloured boxes as tracks and knobs, dark-themed native buttons): least code, but square, slightly blocky — about 80 % of the look.
- **B. GDI+ custom-drawn controls (chosen by the user):** sliders, switch, pills and panels drawn anti-aliased with gdiplus.dll (built into Windows). Closest to the reference; still one file. Costs ~300 lines of drawing and mouse handling.
- **C. WebView2 HTML UI inside AHK:** easiest to restyle, would let Impeccable work, but needs a downloaded third-party library and the WebView2 runtime, opens slower, more moving parts.

## Approved layout (A · stacked) — top to bottom
Window ≈ 400 × 640 (at 100 % scaling), dark native title bar "Monitor Control" with the usual – and ✕.

1. **Picture** panel
   - Line: `Brightness`  [Night 30%] [Day 70%] pills  ……  big readout **70** (number only, no % sign).
   - Slider row: `◀` slider `▶`.
   - Thin divider.
   - Line: `Contrast` …… big readout **50**.
   - Slider row: `◀` slider `▶`.
2. **Colour** panel
   - Rows `Red` / `Green` / `Blue`: label, slider, value on the right. Slider fill and knob tinted red / green / blue.
   - "Test screen" caption, then a segmented row `Grey | White | Black | Off`.
   - Row of outline buttons: `Undo changes | Factory 6500K | Original`.
3. **Settings** panel
   - `Night [30] %   Day [70] %   Step [5] %` (editable number boxes).
   - Toggle switch `Start with Windows`, and a `Save` button on the right.

Colours (from the mockup): window #1C1C1C, panel #282828 with #323232 border and ~6 px rounded corners, track #4A4A4A, accent #4FC3F7 (brightness, contrast, active pills/buttons, switch on), red #EF6B6B, green #6BD88A, blue #5AA8FF, flat button #3A3A3A, primary text #E6E6E6, secondary #A8A8A8. Font Segoe UI; readouts ~24 px semibold.

## Behaviour of the new controls
- **Slider:** click anywhere on the track jumps there and starts dragging; drag updates value live (through the existing `QueueValue` → 60 ms batched write). Mouse wheel over a slider: ±1.
- **◀ ▶:** ±1 per click (existing `NudgeValue`); holding repeats (~400 ms delay, then ~60 ms).
- **Night / Day pills:** set brightness to the preset (existing `SetBrightness`). The pill whose value equals the current brightness is shown active (accent fill).
- **Test screen segment:** Grey / White / Black show the test screen; Off hides it. The active one is highlighted; Off is active when no test screen is up.
- **Buttons and pills:** lighter shade on hover, darker on press.
- **Start with Windows switch:** flips visually on click; applied on Save, as today.
- **Save:** same validation and saving as today; instead of the green "Saved" text, the button briefly reads "Saved ✓" (~2.5 s).
- **Close:** the bottom Close button goes (not in the mockup); ✕ and Esc still close, Esc still closes a test screen first.
- Refreshing values from the monitor, "touched" tracking and the popup-above-window placement work as today.
- A brightness hotkey pressed while the window is open moves the slider, readout and active pill straight away (as the slider does today).
- After Save, the pills show the new Night/Day values.
- "Undo changes" still also resets Contrast (it now sits in the Picture panel, but it's still one of the values captured when the window opens). Brightness is not part of Undo, as today.
- Before the first read from the monitor, a value nobody has read yet shows "–" instead of a made-up 50.
- Window stays always-on-top and is opened/closed the same ways (tray click, Ctrl+Alt+C, shortcuts with `show`).

## Constraints
- AutoHotkey v2, single script at `C:\Program Files\BrightnessHotkeys\brightness.ahk` (user has Modify rights).
- Windows 11 (dark title bar via DwmSetWindowAttribute; rounded window corners come from Windows).
- Gui coordinates are DPI-scaled; GDI+ drawing must scale by `A_ScreenDPI / 96`.

## Builder's calls (proposed by Claude, open to correction)
- Draw the whole client area into one off-screen GDI+ bitmap and show it in a single Picture control; redraw the bitmap on any change (cheap at this size). Mouse handled with OnMessage on that control (button down / move / up / wheel), hit-testing against stored rectangles.
- The three Night/Day/Step number boxes stay real Edit controls placed over the drawing, dark-coloured via WM_CTLCOLOREDIT, so typing works normally.
- Keep the native title bar, made dark (DWMWA_USE_IMMERSIVE_DARK_MODE, caption colour #1C1C1C) — moving, snapping and ✕ keep working.
- Brightness popup: keep behaviour; give it rounded corners and the same panel/accent colours so it matches.
- Save the current script as `brightness.ahk.bak` before replacing the window code.
- Verify by running the script and checking the window at the user's scaling, plus dragging each slider, the pills, test screens, Save and Esc.
