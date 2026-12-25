#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent

; ===== Monitor Control =====
; Brightness hotkeys + one window for brightness, colour and settings.
; Night/Day presets and step size live in settings.ini (edit them in the window).
;
; Hotkeys (^ = Ctrl, ! = Alt, + = Shift, # = Win):
$^!Up::   ChangeBrightness("up")
$^!Down:: ChangeBrightness("down")
$^!b::    ChangeBrightness("toggle")
$^!c::    ToggleWindow()
$^!p::    ToggleScreen("p")           ; new key? change it in both places
; ============================

POPUP_MS      := 1000
SETTINGS_FILE := A_ScriptDir "\settings.ini"
PROFILE_FILE  := A_ScriptDir "\monitor-profile.ini"
BACKUP_FILE   := A_ScriptDir "\monitor-settings-original.json"
STARTUP_LNK   := A_Startup "\Brightness Hotkeys.lnk"

global NIGHT := ReadSetting("Night", 30), DAY := ReadSetting("Day", 70), STEP := ReadSetting("Step", 5)
global gProfile := ReadColourProfile(PROFILE_FILE)

global gLevel := -1, gLastTick := 0
global gScreenOn := true, gWokeAt := 0   ; kept up to date by PowerBroadcast
global gPopup := 0, gText := 0, gBar := 0, gAlpha := 0, gPopBase := [0, 0, 0, 0]
global gWin := 0, gTest := 0, gEdNight := 0, gEdDay := 0, gEdStep := 0, gCanvas := 0, gL := 0
global gVals := Map(), gOpenVals := Map(), gPending := Map(), gTouched := Map()
TRACK_CODES := [0x10, 0x12, 0x16, 0x18, 0x1A]
; Window colours as 0xAARRGGBB for GDI+.
THEME := Map("win", 0xFF1C1C1C, "panel", 0xFF282828, "border", 0xFF323232, "track", 0xFF4A4A4A
    , "accent", 0xFF4FC3F7, "red", 0xFFEF6B6B, "green", 0xFF6BD88A, "blue", 0xFF5AA8FF
    , "btn", 0xFF3A3A3A, "outline", 0xFF444444, "text", 0xFFE6E6E6, "dim", 0xFFA8A8A8, "onAccent", 0xFF0D2430, "onRed", 0xFF2A1010)
; What the drawn window shows (see RenderUI). gVals is shared, so value changes show up on the next Redraw.
global gRepeat := [0, 0]            ; code and direction of the ◀ ▶ being held
global gLastXY := [0, 0]            ; last mouse position over the drawing (client pixels)
global gSt := Map("vals", gVals, "hover", "", "pressed", "", "test", "", "startOn", false, "saved", false, "night", NIGHT, "day", DAY)
gSt["factoryReady"] := gProfile.FactoryGains.Count > 0

; The unit tests (tests\mc-tests.ahk) set MC_TEST and include this file without starting the app.
if !IsSet(MC_TEST)
    Startup()

Startup() {
    if !FileExist(SETTINGS_FILE)
        WriteSettings()

    ; ---------- Tray ----------
    if FileExist(A_WinDir "\System32\dccw.exe")
        TraySetIcon(A_WinDir "\System32\dccw.exe")
    UpdateTrayTip()
    WatchScreen()
    A_TrayMenu.Insert("1&", "Open Monitor Control", (*) => OpenWindow())
    A_TrayMenu.Insert("2&")
    A_TrayMenu.Default := "Open Monitor Control"
    A_TrayMenu.ClickCount := 1          ; one click on the tray icon opens the window

    ; Build the window now so opening it later is instant.
    BuildWindow()
    PlaceWindow()
    if (A_Args.Length && A_Args[1] = "show")
        OpenWindow()
    else
        SetTimer(() => RefreshFromMonitor(false), -500)   ; pre-fill values without changing the colour mode
}

FmtVal(v) => v < 0 ? "–" : String(v)

; ---------- Layout ----------

; Everything the window draws or clicks, in real pixels (S = A_ScreenDPI / 96).
; Ids starting with "t" are text labels; HitTest ignores them and the panels.
Layout(S) {
    L := Map(), y0 := 0
    R(id, x, y, w, h) => L[id] := {x: Round(x * S), y: Round((y0 + y) * S), w: Round(w * S), h: Round(h * S)}
    ; Turn screen off: a bar across the top.
    R("btnScreenOff", 10, 10, 380, 36)
    R("tScreenIcon", 20, 10, 24, 36), R("tScreenOff", 50, 10, 200, 36), R("tScreenKey", 250, 10, 126, 36)
    y0 := 44                            ; everything below is measured from under the bar
    ; Picture panel: Brightness, then Contrast directly below.
    R("pnlPicture", 10, 10, 380, 180)
    R("tPicture", 24, 20, 200, 16)
    R("tBrightness", 24, 42, 80, 28)
    R("pillNight", 110, 45, 78, 22)
    R("pillDay", 194, 45, 72, 22)
    R("readout10", 286, 40, 90, 32)
    ; Tracks leave room for the knob (radius 11) at 0 and 100 without covering ◀ ▶.
    R("nudgeL10", 24, 82, 18, 14), R("track10", 56, 82, 288, 14), R("nudgeR10", 358, 82, 18, 14)
    R("divider", 24, 110, 352, 1)
    R("tContrast", 24, 118, 80, 28)
    R("readout12", 286, 116, 90, 32)
    R("nudgeL12", 24, 158, 18, 14), R("track12", 56, 158, 288, 14), R("nudgeR12", 358, 158, 18, 14)
    ; Colour panel: red/green/blue, test screens, resets.
    R("pnlColour", 10, 198, 380, 226)
    R("tColour", 24, 208, 200, 16)
    for i, code in ["16", "18", "1A"] {
        y := 230 + (i - 1) * 30
        R("tRow" code, 24, y, 64, 30), R("track" code, 96, y + 8, 236, 14), R("val" code, 340, y, 36, 30)
    }
    R("tTest", 24, 324, 200, 16)
    for i, id in ["segGrey", "segWhite", "segBlack", "segOff"]
        R(id, 24 + (i - 1) * 89.5, 344, 83.5, 28)
    for i, id in ["btnUndo", "btnFactory", "btnOriginal"]
        R(id, 24 + (i - 1) * 119.33, 382, 113.33, 28)
    ; Settings panel.
    R("pnlSettings", 10, 432, 380, 110)
    R("tSettings", 24, 442, 200, 16)
    R("tNight", 24, 464, 40, 26), R("edNight", 66, 464, 46, 26), R("tPct1", 114, 464, 16, 26)
    R("tDay", 140, 464, 32, 26), R("edDay", 174, 464, 46, 26), R("tPct2", 222, 464, 16, 26)
    R("tStep", 248, 464, 36, 26), R("edStep", 286, 464, 46, 26), R("tPct3", 334, 464, 16, 26)
    R("switchStart", 24, 500, 180, 28)
    R("btnSave", 296, 500, 80, 28)
    L["winW"] := Round(400 * S), L["winH"] := Round((y0 + 552) * S), L["S"] := S
    return L
}

; Ids the mouse can press (ed* are real Edit controls, not drawn).
IsClickable(id) => RegExMatch(id, "^(pill|track|nudge|seg|btn|switch)")

; Value 0–100 for a mouse x over a track, clamped.
SliderValueAt(x, track) => Max(0, Min(100, Round((x - track.x) * 100 / track.w)))

HitTest(L, x, y) {
    slack := Round(8 * L["S"])
    for id, r in L {
        if !IsObject(r) || !IsClickable(id)
            continue
        dy := RegExMatch(id, "^(track|nudge)") ? slack : 0   ; thin targets get a vertical margin
        if (x >= r.x && x < r.x + r.w && y >= r.y - dy && y < r.y + r.h + dy)
            return id
    }
    return ""
}

ActivePreset(level, night, day) => level = night ? "night" : level = day ? "day" : ""

Nudged(v, d) => v < 0 ? -1 : Max(0, Min(100, v + d))

ValidSettings(n, d, s) => IsInteger(n) && IsInteger(d) && IsInteger(s) && n >= 0 && n <= 100 && d >= 0 && d <= 100 && s >= 1 && s <= 50

; ---------- Drawing (GDI+) ----------
GdipInit() {
    static token := 0
    if token
        return
    DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
    si := Buffer(24, 0), NumPut("UInt", 1, si)
    DllCall("gdiplus\GdiplusStartup", "Ptr*", &token, "Ptr", si, "Ptr", 0)
}

; Lighter (d > 0) or darker (d < 0) version of a colour.
Shade(argb, d) {
    out := argb & 0xFF000000
    loop 3 {
        sh := (A_Index - 1) * 8
        out |= Max(0, Min(255, ((argb >> sh) & 0xFF) + d)) << sh
    }
    return out
}

; Draws the whole window client area; returns an HBITMAP the caller owns.
; st: vals (code -> value), hover, pressed, test, startOn, saved, night, day.
RenderUI(L, st) {
    S := L["S"], W := L["winW"], H := L["winH"], vals := st["vals"]
    DllCall("gdiplus\GdipCreateBitmapFromScan0", "Int", W, "Int", H, "Int", 0, "Int", 0x26200A, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", 4)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 5)
    DllCall("gdiplus\GdipGraphicsClear", "Ptr", g, "UInt", THEME["win"])

    ; Hover lightens, press darkens.
    State(id, c) => st["pressed"] = id ? Shade(c, -12) : st["hover"] = id ? Shade(c, 12) : c
    Txt(id, text, size, colour := THEME["text"], bold := false, align := 0) => DrawTextIn(g, L[id], text, size * S, colour, bold, align)

    ; Turn screen off: the only red button, so it stands out
    r := L["btnScreenOff"], FillRound(g, State("btnScreenOff", THEME["red"]), r.x, r.y, r.w, r.h, 6 * S)
    DrawTextIn(g, L["tScreenIcon"], Chr(0xE7E8), 16 * S, THEME["onRed"], false, 1, "Segoe MDL2 Assets")   ; power symbol
    Txt("tScreenOff", "Turn screen off", 14, THEME["onRed"], true)
    Txt("tScreenKey", "Ctrl+Alt+P", 12, THEME["onRed"], false, 2)

    ; Panels and captions
    for id in ["pnlPicture", "pnlColour", "pnlSettings"] {
        r := L[id]
        FillRound(g, THEME["panel"], r.x, r.y, r.w, r.h, 6 * S)
        StrokeRound(g, THEME["border"], r.x + 0.5, r.y + 0.5, r.w - 1, r.h - 1, 6 * S, Max(1, Round(S)))
    }
    for id, text in Map("tPicture", "Picture", "tColour", "Colour", "tSettings", "Settings", "tTest", "Test screen")
        Txt(id, text, 12, THEME["dim"])
    r := L["divider"], FillRound(g, 0xFF343434, r.x, r.y, r.w, Max(1, Round(S)), 0)

    ; Brightness and Contrast: name, readout
    Txt("tBrightness", "Brightness", 13), Txt("tContrast", "Contrast", 13)
    Txt("readout10", FmtVal(vals.Has(0x10) ? vals[0x10] : -1), 24, 0xFFFFFFFF, true, 2)
    Txt("readout12", FmtVal(vals.Has(0x12) ? vals[0x12] : -1), 24, 0xFFFFFFFF, true, 2)

    ; Night/Day pills
    act := ActivePreset(vals.Has(0x10) ? vals[0x10] : -1, st["night"], st["day"])
    for id, text in Map("pillNight", "Night " st["night"] "%", "pillDay", "Day " st["day"] "%") {
        on := (id = "pillNight" && act = "night") || (id = "pillDay" && act = "day")
        r := L[id], FillRound(g, State(id, on ? THEME["accent"] : THEME["btn"]), r.x, r.y, r.w, r.h, r.h / 2)
        Txt(id, text, 11, on ? THEME["onAccent"] : THEME["text"], on, 1)
    }

    ; Nudge arrows
    for code in ["10", "12"] {
        for side in ["L", "R"] {
            id := "nudge" side code, r := L[id], c := State(id, st["hover"] = id ? THEME["text"] : 0xFF7C7C7C)
            cx := r.x + r.w / 2, cy := r.y + r.h / 2, a := 5 * S
            pts := side = "L" ? [cx - a, cy, cx + a * 0.8, cy - a, cx + a * 0.8, cy + a] : [cx + a, cy, cx - a * 0.8, cy - a, cx - a * 0.8, cy + a]
            FillPoly(g, c, pts)
        }
    }

    ; Sliders
    for code, colour in Map(0x10, THEME["accent"], 0x12, THEME["accent"], 0x16, THEME["red"], 0x18, THEME["green"], 0x1A, THEME["blue"]) {
        id := "track" Format("{:X}", code), r := L[id], cy := r.y + r.h / 2, t := 4 * S
        FillRound(g, THEME["track"], r.x, cy - t / 2, r.w, t, t / 2)
        v := vals.Has(code) ? vals[code] : -1
        if (v < 0)
            continue
        fx := r.x + r.w * v / 100
        if (fx > r.x + 1)
            FillRound(g, colour, r.x, cy - t / 2, fx - r.x, t, t / 2)
        FillCircle(g, State(id, THEME["btn"]), fx, cy, 11 * S)
        FillCircle(g, colour, fx, cy, 7 * S)
    }

    ; Red / Green / Blue labels and values
    for code, name in Map("16", "Red", "18", "Green", "1A", "Blue") {
        Txt("tRow" code, name, 13)
        v := vals.Has(Integer("0x" code)) ? vals[Integer("0x" code)] : -1
        Txt("val" code, FmtVal(v), 13, 0xFFFFFFFF, true, 2)
    }

    ; Test screen segments
    for id, text in Map("segGrey", "Grey", "segWhite", "White", "segBlack", "Black", "segOff", "Off") {
        on := (id = "segOff" && st["test"] = "") || (id = "seg" st["test"])
        r := L[id], FillRound(g, State(id, on ? THEME["accent"] : THEME["btn"]), r.x, r.y, r.w, r.h, 4 * S)
        Txt(id, text, 12, on ? THEME["onAccent"] : THEME["text"], on, 1)
    }

    ; Outline buttons
    for id, text in Map("btnUndo", "Undo changes", "btnFactory", "Factory 6500K", "btnOriginal", "Original") {
        r := L[id]
        FillRound(g, State(id, st["hover"] = id || st["pressed"] = id ? THEME["btn"] : THEME["panel"]), r.x, r.y, r.w, r.h, 4 * S)
        StrokeRound(g, THEME["outline"], r.x + 0.5, r.y + 0.5, r.w - 1, r.h - 1, 4 * S, Max(1, Round(S)))
        ink := id = "btnFactory" && !st.Get("factoryReady", false) ? THEME["dim"] : THEME["text"]
        Txt(id, text, 12, ink, false, 1)
    }

    ; Settings: labels, number-box backgrounds (the Edit controls sit on top), switch, Save
    for id, text in Map("tNight", "Night", "tDay", "Day", "tStep", "Step")
        Txt(id, text, 13)
    for id in ["tPct1", "tPct2", "tPct3"]
        Txt(id, "%", 13, THEME["dim"])
    for id in ["edNight", "edDay", "edStep"] {
        r := L[id]
        FillRound(g, 0xFF1F1F1F, r.x, r.y, r.w, r.h, 4 * S)
        StrokeRound(g, 0xFF3C3C3C, r.x + 0.5, r.y + 0.5, r.w - 1, r.h - 1, 4 * S, Max(1, Round(S)))
    }
    r := L["switchStart"], sw := 36 * S, sh := 18 * S, sy := r.y + (r.h - sh) / 2, on := st["startOn"]
    FillRound(g, State("switchStart", on ? THEME["accent"] : THEME["track"]), r.x, sy, sw, sh, sh / 2)
    FillCircle(g, on ? THEME["onAccent"] : 0xFFBDBDBD, on ? r.x + sw - sh / 2 : r.x + sh / 2, sy + sh / 2, 6 * S)
    DrawTextIn(g, {x: r.x + sw + 10 * S, y: r.y, w: r.w - sw - 10 * S, h: r.h}, "Start with Windows", 13 * S, THEME["text"], false, 0)
    r := L["btnSave"], FillRound(g, State("btnSave", THEME["accent"]), r.x, r.y, r.w, r.h, 4 * S)
    Txt("btnSave", st["saved"] ? "Saved ✓" : "Save", 12, THEME["onAccent"], true, 1)

    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipCreateHBITMAPFromBitmap", "Ptr", bmp, "Ptr*", &hbm := 0, "UInt", THEME["win"])
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    return hbm
}

WithBrush(argb, fn) {
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &b := 0)
    fn(b)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", b)
}

RoundPath(x, y, w, h, r) {
    DllCall("gdiplus\GdipCreatePath", "Int", 0, "Ptr*", &p := 0)
    r := Min(r, w / 2, h / 2)
    if (r <= 0) {
        DllCall("gdiplus\GdipAddPathRectangle", "Ptr", p, "Float", x, "Float", y, "Float", w, "Float", h)
        return p
    }
    d := r * 2
    DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x, "Float", y, "Float", d, "Float", d, "Float", 180, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x + w - d, "Float", y, "Float", d, "Float", d, "Float", 270, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x + w - d, "Float", y + h - d, "Float", d, "Float", d, "Float", 0, "Float", 90)
    DllCall("gdiplus\GdipAddPathArc", "Ptr", p, "Float", x, "Float", y + h - d, "Float", d, "Float", d, "Float", 90, "Float", 90)
    DllCall("gdiplus\GdipClosePathFigure", "Ptr", p)
    return p
}

FillRound(g, argb, x, y, w, h, r) {
    p := RoundPath(x, y, w, h, r)
    WithBrush(argb, (b) => DllCall("gdiplus\GdipFillPath", "Ptr", g, "Ptr", b, "Ptr", p))
    DllCall("gdiplus\GdipDeletePath", "Ptr", p)
}

StrokeRound(g, argb, x, y, w, h, r, width) {
    p := RoundPath(x, y, w, h, r)
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", width, "Int", 2, "Ptr*", &pen := 0)
    DllCall("gdiplus\GdipDrawPath", "Ptr", g, "Ptr", pen, "Ptr", p)
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeletePath", "Ptr", p)
}

FillCircle(g, argb, cx, cy, rad) =>
    WithBrush(argb, (b) => DllCall("gdiplus\GdipFillEllipse", "Ptr", g, "Ptr", b, "Float", cx - rad, "Float", cy - rad, "Float", rad * 2, "Float", rad * 2))

FillPoly(g, argb, pts) {
    n := pts.Length // 2, buf := Buffer(8 * n)
    for i, v in pts
        NumPut("Float", v, buf, (i - 1) * 4)
    WithBrush(argb, (b) => DllCall("gdiplus\GdipFillPolygon", "Ptr", g, "Ptr", b, "Ptr", buf, "Int", n, "Int", 0))
}

; align: 0 left, 1 centre, 2 right; always vertically centred, one line.
DrawTextIn(g, r, text, sizePx, argb, bold, align, family := "Segoe UI") {
    static fonts := Map(), formats := Map()
    key := Round(sizePx * 10) "|" bold "|" family
    if !fonts.Has(key) {
        DllCall("gdiplus\GdipCreateFontFamilyFromName", "WStr", family (bold ? " Semibold" : ""), "Ptr", 0, "Ptr*", &fam := 0)
        DllCall("gdiplus\GdipCreateFont", "Ptr", fam, "Float", sizePx, "Int", 0, "Int", 2, "Ptr*", &font := 0)
        DllCall("gdiplus\GdipDeleteFontFamily", "Ptr", fam)   ; the font keeps what it needs
        fonts[key] := font
    }
    if !formats.Has(align) {
        DllCall("gdiplus\GdipCreateStringFormat", "Int", 0x1000, "Int", 0, "Ptr*", &fmt := 0)
        DllCall("gdiplus\GdipSetStringFormatAlign", "Ptr", fmt, "Int", align)
        DllCall("gdiplus\GdipSetStringFormatLineAlign", "Ptr", fmt, "Int", 1)
        formats[align] := fmt
    }
    rc := Buffer(16), NumPut("Float", r.x, "Float", r.y, "Float", r.w, "Float", r.h, rc)
    WithBrush(argb, (b) => DllCall("gdiplus\GdipDrawString", "Ptr", g, "WStr", text, "Int", -1, "Ptr", fonts[key], "Ptr", rc, "Ptr", formats[align], "Ptr", b))
}

; ---------- Settings ----------
; The colour mode and factory gains are optional, monitor-specific settings.
ReadColourProfile(path) {
    ReadNumber(key, maximum) {
        value := Trim(IniRead(path, "Colour", key, ""))
        return RegExMatch(value, "^[0-9]{1,3}$") && Integer(value) <= maximum ? Integer(value) : -1
    }
    preset := ReadNumber("UserPreset", 255)
    gains := Map()
    for code, key in Map(0x16, "FactoryRed", 0x18, "FactoryGreen", 0x1A, "FactoryBlue") {
        gain := ReadNumber(key, 100)
        if (gain < 0) {
            gains.Clear()
            break
        }
        gains[code] := gain
    }
    return {UserPreset: preset, FactoryGains: gains}
}

ReadSetting(key, def) {
    v := IniRead(SETTINGS_FILE, "Brightness", key, def)
    return IsInteger(v) ? Integer(v) : def
}

WriteSettings() {
    IniWrite(NIGHT, SETTINGS_FILE, "Brightness", "Night")
    IniWrite(DAY, SETTINGS_FILE, "Brightness", "Day")
    IniWrite(STEP, SETTINGS_FILE, "Brightness", "Step")
}

UpdateTrayTip() {
    A_IconTip := "Monitor Control (Ctrl+Alt+C)`nCtrl+Alt+Up/Down: " STEP "% steps`nCtrl+Alt+B: " NIGHT "% / " DAY "%`nCtrl+Alt+P: screen on/off"
}

; ---------- Brightness hotkeys ----------
ChangeBrightness(mode) {
    global gLevel
    ; Re-read the real level after a pause, in case it was changed on the monitor itself.
    if (gLevel < 0 || A_TickCount - gLastTick > 3000) {
        lvl := ReadVcp(0x10)
        if (lvl < 0) {
            ShowPopup("Monitor not responding (DDC/CI off?)", 0)
            return
        }
        gLevel := lvl
    }
    switch mode {
        case "up":     target := Min(100, gLevel + STEP)
        case "down":   target := Max(0, gLevel - STEP)
        case "toggle": target := Abs(gLevel - NIGHT) > Abs(gLevel - DAY) ? NIGHT : DAY
    }
    SetBrightness(target)
}

SetBrightness(v) {
    global gLevel, gLastTick
    ShowPopup("Brightness " v "%", v)      ; show first: talking to the monitor takes ~50-100 ms
    WriteVcps(Map(0x10, v))
    gLevel := v, gLastTick := A_TickCount
    if gWin
        ShowValue(0x10, v), gTouched[0x10] := true
}

; ---------- Screen off: hotkey and button ----------
; Windows switches the screen off (the PC keeps running); any key or mouse movement wakes it.
; The monitor's own power control (VCP 0xD6) was tried first: "off" (4) wakes itself after a few
; seconds, and after "off by button" (5) only the monitor's button brings it back.

; Pressing Ctrl+Alt+P on a dark screen: Ctrl already wakes it, then P arrives. A press (or a click on
; the button) while the screen is off, or just after it woke, therefore means "on", not "off again".
IsWakePress(screenOn, msSinceWake) => !screenOn || msSinceWake < 3000

ToggleScreen(hotkeyKey) {
    wake := IsWakePress(gScreenOn, A_TickCount - gWokeAt)
    for k in [hotkeyKey, "Ctrl", "Alt"]    ; letting go of a key would wake the screen again
        KeyWait k
    if !wake
        ScreenOff(300)
}

ScreenButton() {
    if IsWakePress(gScreenOn, A_TickCount - gWokeAt)
        return
    ShowPopup("Let go of the mouse…", 0)
    SetTimer(() => ScreenOff(1000), -1)    ; longer than the hotkey: your hand is still on the mouse
}

; Switches the screen off after quietMs without input (or 10 times that at most), because a nudge
; of the mouse right after would wake it again.
ScreenOff(quietMs) {
    loop quietMs // 5
        Sleep 50
    until A_TimeIdle >= quietMs
    DllCall("PostMessage", "Ptr", A_ScriptHwnd, "UInt", 0x112, "Ptr", 0xF170, "Ptr", 2)   ; WM_SYSCOMMAND, SC_MONITORPOWER, off
}

; Asks Windows to tell us when the screen goes off or comes back (GUID_CONSOLE_DISPLAY_STATE).
WatchScreen() {
    guid := Buffer(16)
    DllCall("ole32\CLSIDFromString", "WStr", "{6FE69556-704A-47A0-8F24-C28D936FDA47}", "Ptr", guid)
    OnMessage(0x218, PowerBroadcast)       ; WM_POWERBROADCAST
    DllCall("RegisterPowerSettingNotification", "Ptr", A_ScriptHwnd, "Ptr", guid, "UInt", 0, "Ptr")
}

PowerBroadcast(wParam, lParam, msg, hwnd) {
    global gScreenOn, gWokeAt
    if (wParam != 0x8013 || NumGet(lParam, 0, "UInt") != 0x6FE69556)   ; PBT_POWERSETTINGCHANGE for the screen
        return
    isOn := NumGet(lParam, 20, "UInt") != 0    ; 0 off, 1 on, 2 dimmed
    if (isOn && !gScreenOn)
        gWokeAt := A_TickCount
    gScreenOn := isOn
}

; ---------- Window ----------
ToggleWindow() {
    if (gWin && DllCall("IsWindowVisible", "Ptr", gWin.Hwnd))
        CloseWindow()
    else
        OpenWindow()
}

OpenWindow() {
    global gProfile
    if !gWin
        BuildWindow()
    if DllCall("IsWindowVisible", "Ptr", gWin.Hwnd) {
        WinActivate(gWin)
        return
    }
    ; Show straight away with the last known values; the monitor is read just after (DDC reads are slow).
    gProfile := ReadColourProfile(PROFILE_FILE)
    gSt["factoryReady"] := gProfile.FactoryGains.Count > 0
    gTouched.Clear()
    gEdNight.Value := NIGHT, gEdDay.Value := DAY, gEdStep.Value := STEP
    gSt["startOn"] := FileExist(STARTUP_LNK) ? true : false
    gSt["saved"] := false, gSt["hover"] := "", gSt["pressed"] := ""
    gSt["night"] := NIGHT, gSt["day"] := DAY
    Redraw()
    ; Bottom-right corner, in real screen pixels.
    PlaceWindow()
    gWin.Show()
    ; Keep focus off the number boxes (no highlighted Night value): park it on the drawing.
    ; Deferred because activation re-focuses the first box.
    SetTimer(() => DllCall("SetFocus", "Ptr", gCanvas.Hwnd), -30)
    SetTimer(() => RefreshFromMonitor(true), -1)
}

; Only the first time; after that Windows remembers where it was, including if you moved it.
PlaceWindow() {
    static placed := false
    if placed
        return
    MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
    gWin.Show("Hide AutoSize")
    WinGetPos(, , &w, &h, gWin)
    WinMove(Max(l, r - w - 24), Max(t, b - h - 24), , , gWin)
    placed := true
}

; Reads the monitor through one handle and updates the window.
; Skips any control you've already changed since opening, so your first drag isn't undone.
RefreshFromMonitor(ensurePreset) {
    global gLevel, gLastTick
    mons := GetPhysicalMonitors()
    if !mons.Length
        return
    h := mons[1]
    ; Some monitors require a specific mode before they accept RGB gain changes.
    if (ensurePreset && gProfile.UserPreset >= 0 && ReadOne(h, 0x14) != gProfile.UserPreset) {
        DllCall("dxva2\SetVCPFeature", "Ptr", h, "UChar", 0x14, "UInt", gProfile.UserPreset)
        Sleep 400
    }
    gOpenVals.Clear()
    for code in TRACK_CODES {
        v := ReadOne(h, code)
        if (v < 0)
            continue
        if (code != 0x10)
            gOpenVals[code] := v
        if !gTouched.Has(code)
            gVals[code] := v
    }
    DestroyMonitors(mons)
    Redraw()
    if (gVals.Has(0x10) && !gTouched.Has(0x10))
        gLevel := gVals[0x10], gLastTick := A_TickCount
}

ReadOne(h, code) {
    cur := 0, mx := 0
    return DllCall("dxva2\GetVCPFeatureAndVCPFeatureReply", "Ptr", h, "UChar", code, "Ptr", 0, "UInt*", &cur, "UInt*", &mx) ? cur : -1
}

CloseWindow() {
    FlushPending()
    HideTestScreen()
    if gWin
        gWin.Hide()
}

BuildWindow() {
    global gWin, gEdNight, gEdDay, gEdStep, gCanvas, gL
    GdipInit()
    gL := Layout(A_ScreenDPI / 96)
    gWin := Gui("+AlwaysOnTop -DPIScale -MaximizeBox", "Monitor Control")
    gWin.BackColor := "1C1C1C"
    gWin.MarginX := 0, gWin.MarginY := 0
    ; The number boxes are real Edit controls sitting on the drawing. Created first so they stay on top.
    gWin.SetFont("s10 cFFFFFF", "Segoe UI")
    gEdNight := gWin.AddEdit(EditPos("edNight") " -E0x200 Center Number Limit3", NIGHT)
    gEdDay := gWin.AddEdit(EditPos("edDay") " -E0x200 Center Number Limit3", DAY)
    gEdStep := gWin.AddEdit(EditPos("edStep") " -E0x200 Center Number Limit2", STEP)
    ; Everything else is one bitmap: SS_BITMAP (0xE) | SS_NOTIFY (0x100) | WS_CLIPSIBLINGS (0x4000000).
    gCanvas := gWin.AddText("x0 y0 w" gL["winW"] " h" gL["winH"] " 0xE 0x100 0x4000000")
    ; Dark title bar (Windows 11): immersive dark mode + caption colour (COLORREF 0x00BBGGRR).
    DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", gWin.Hwnd, "Int", 20, "Int*", 1, "Int", 4)
    DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", gWin.Hwnd, "Int", 35, "Int*", 0x1C1C1C, "Int", 4)
    OnMessage(0x133, CtlColorEdit)   ; WM_CTLCOLOREDIT
    OnMessage(0x138, CtlColorCanvas) ; WM_CTLCOLORSTATIC
    OnMessage(0x201, MouseDown)      ; WM_LBUTTONDOWN
    OnMessage(0x203, MouseDown)      ; WM_LBUTTONDBLCLK: quick second click counts as a click
    OnMessage(0x200, MouseMove)      ; WM_MOUSEMOVE
    OnMessage(0x202, MouseUp)        ; WM_LBUTTONUP
    OnMessage(0x20A, MouseWheel)     ; WM_MOUSEWHEEL
    OnMessage(0x2A3, MouseLeave)     ; WM_MOUSELEAVE
    OnMessage(0x215, CaptureLost)    ; WM_CAPTURECHANGED
    gWin.OnEvent("Close", (*) => CloseWindow())
    gWin.OnEvent("Escape", (*) => (gTest && DllCall("IsWindowVisible", "Ptr", gTest.Hwnd)) ? HideTestScreen() : CloseWindow())
    Redraw()
}

; Edit control placed inside its drawn box, vertically centred, no border.
EditPos(id) {
    r := gL[id], S := gL["S"], h := Round(18 * S)
    return "x" (r.x + Round(6 * S)) " y" (r.y + (r.h - h) // 2) " w" (r.w - Round(12 * S)) " h" h
}

CtlColorEdit(wParam, lParam, msg, hwnd) {
    static brush := DllCall("CreateSolidBrush", "UInt", 0x1F1F1F, "Ptr")
    if !(gEdNight && (lParam = gEdNight.Hwnd || lParam = gEdDay.Hwnd || lParam = gEdStep.Hwnd))
        return
    DllCall("SetTextColor", "Ptr", wParam, "UInt", 0xFFFFFF)
    DllCall("SetBkColor", "Ptr", wParam, "UInt", 0x1F1F1F)
    return brush
}

; The picture control fills itself with this brush before copying the image in. A real brush can
; show on screen for a frame (flicker on every hover change); the empty brush makes the fill a no-op.
CtlColorCanvas(wParam, lParam, msg, hwnd) {
    if (gCanvas && lParam = gCanvas.Hwnd)
        return DllCall("GetStockObject", "Int", 5, "Ptr")   ; NULL_BRUSH
}

; Re-draws the window from gSt / gVals.
Redraw() {
    if !gCanvas
        return
    hbm := RenderUI(gL, gSt)
    old := SendMessage(0x172, 0, hbm, gCanvas)          ; STM_SETIMAGE, IMAGE_BITMAP
    if old
        DllCall("DeleteObject", "Ptr", old)
    if (SendMessage(0x173, 0, 0, gCanvas) != hbm)       ; STM_GETIMAGE: the control kept its own copy
        DllCall("DeleteObject", "Ptr", hbm)
}

ShowValue(code, v) {
    gVals[code] := v
    Redraw()
}

LoadValues() {
    for code in TRACK_CODES {
        v := ReadVcp(code)
        if (v >= 0)
            gVals[code] := v
        else if gVals.Has(code)
            gVals.Delete(code)
    }
    Redraw()
}

NudgeValue(code, d) {
    if !gVals.Has(code)
        return                          ; not read from the monitor yet
    v := Nudged(gVals[code], d)
    if (v != gVals[code])
        QueueValue(code, v)
}

QueueValue(code, v) {
    gTouched[code] := true
    gVals[code] := v
    gPending[code] := v
    SetTimer(FlushPending, -60)   ; group rapid slider moves into one write
    Redraw()
}

FlushPending() {
    global gLevel, gLastTick
    if !gPending.Count
        return
    batch := gPending.Clone()
    gPending.Clear()
    WriteVcps(batch)
    if batch.Has(0x10)
        gLevel := batch[0x10], gLastTick := A_TickCount
}

ApplyValues(vals) {
    FlushPending()
    for code, v in vals
        gVals[code] := v, gTouched[code] := true
    Redraw()
    WriteVcps(vals)
}

RestoreOriginal() {
    global gLevel
    if !FileExist(BACKUP_FILE) {
        MsgBox("Backup not found:`n" BACKUP_FILE, "Monitor Control", "Icon! Owner" gWin.Hwnd)
        return
    }
    txt := FileRead(BACKUP_FILE)
    preset := Map(), others := Map(), pos := 1
    while (pos := RegExMatch(txt, '"Code":\s*"0x([0-9A-Fa-f]+)"[^}]*?"Value":\s*(\d+)', &m, pos)) {
        code := Integer("0x" m[1])
        if (code = 0x14)
            preset[code] := Integer(m[2])
        else
            others[code] := Integer(m[2])
        pos += m.Len
    }
    FlushPending()
    WriteVcps(preset, true)       ; colour mode first, then the values that belong to it
    Sleep 400
    WriteVcps(others, true)
    gLevel := -1
    Sleep 200
    LoadValues()
}

SaveSettings() {
    global NIGHT, DAY, STEP
    n := gEdNight.Value, d := gEdDay.Value, s := gEdStep.Value
    if !ValidSettings(n, d, s) {
        MsgBox("Night and Day must be 0–100, and Step 1–50.", "Monitor Control", "Icon! Owner" gWin.Hwnd)
        return
    }
    NIGHT := Integer(n), DAY := Integer(d), STEP := Integer(s)
    WriteSettings()
    gSt["night"] := NIGHT, gSt["day"] := DAY
    if gSt["startOn"]
        FileCreateShortcut(A_AhkPath, STARTUP_LNK, A_ScriptDir, '"' A_ScriptFullPath '"', "Monitor Control")
    else if FileExist(STARTUP_LNK)
        FileDelete(STARTUP_LNK)
    UpdateTrayTip()
    gSt["saved"] := true
    Redraw()
    SetTimer(ClearSaved, -2500)
}

ClearSaved() {
    gSt["saved"] := false
    Redraw()
}

; ---------- Mouse ----------
; Sliders follow the mouse while pressed; buttons act on release over the same button;
; ◀ ▶ repeat while held; the wheel nudges the slider under the cursor.
LParamXY(lParam) => [lParam << 48 >> 48, lParam << 32 >> 48]   ; signed 16-bit x, y
TrackCode(id) => Integer("0x" SubStr(id, 6))                    ; "track1A" -> 0x1A

MouseDown(wParam, lParam, msg, hwnd) {
    if !(gCanvas && hwnd = gCanvas.Hwnd)
        return
    xy := LParamXY(lParam), id := HitTest(gL, xy[1], xy[2])
    gLastXY[1] := xy[1], gLastXY[2] := xy[2]
    if (id = "")
        return 0
    gSt["pressed"] := id
    DllCall("SetCapture", "Ptr", gCanvas.Hwnd)
    if (InStr(id, "track") = 1) {
        QueueValue(TrackCode(id), SliderValueAt(xy[1], gL[id]))
    } else if (InStr(id, "nudge") = 1) {
        gRepeat[1] := Integer("0x" SubStr(id, 7)), gRepeat[2] := SubStr(id, 6, 1) = "L" ? -1 : 1
        NudgeValue(gRepeat[1], gRepeat[2])
        Redraw()
        SetTimer(RepeatTick, -400)
    } else
        Redraw()
    return 0
}

MouseMove(wParam, lParam, msg, hwnd) {
    if !(gCanvas && hwnd = gCanvas.Hwnd)
        return
    xy := LParamXY(lParam), p := gSt["pressed"]
    gLastXY[1] := xy[1], gLastXY[2] := xy[2]
    if (p != "" && !(wParam & 1)) {      ; MK_LBUTTON gone: the button-up was lost, end the press
        EndPress()
        return 0
    }
    if (InStr(p, "track") = 1) {
        DragTo(p, xy[1])
        return 0
    }
    if (p != "")
        return 0
    id := HitTest(gL, xy[1], xy[2])
    if (id != gSt["hover"]) {
        gSt["hover"] := id
        Redraw()
    }
    ; Ask for WM_MOUSELEAVE so hover clears when the mouse leaves the window.
    tme := Buffer(8 + A_PtrSize * 2, 0)
    NumPut("UInt", tme.Size, "UInt", 2, tme), NumPut("Ptr", gCanvas.Hwnd, tme, 8)
    DllCall("TrackMouseEvent", "Ptr", tme)
    return 0
}

MouseUp(wParam, lParam, msg, hwnd) {
    if !(gCanvas && hwnd = gCanvas.Hwnd)
        return
    id := gSt["pressed"]
    if (id = "")
        return 0
    xy := LParamXY(lParam)
    if (InStr(id, "track") = 1)
        DragTo(id, xy[1])                ; the release point counts even if the last move was dropped
    EndPress()
    if !RegExMatch(id, "^(track|nudge)") && HitTest(gL, xy[1], xy[2]) = id
        DoAction(id)
    return 0
}

; Sets a slider from a mouse x (clamped 0–100); only writes when the value changes.
DragTo(trackId, x) {
    code := TrackCode(trackId), v := SliderValueAt(x, gL[trackId])
    if (!gVals.Has(code) || gVals[code] != v)
        QueueValue(code, v)
}

; Clears the pressed state (mouse up, or capture taken away e.g. by Alt+Tab).
EndPress() {
    SetTimer(RepeatTick, 0)
    gSt["pressed"] := ""
    if (DllCall("GetCapture", "Ptr") = gCanvas.Hwnd)
        DllCall("ReleaseCapture")
    Redraw()
}

CaptureLost(wParam, lParam, msg, hwnd) {
    if (gCanvas && hwnd = gCanvas.Hwnd && gSt["pressed"] != "" && lParam != gCanvas.Hwnd)
        EndPress()
}

; Repeats while ◀ ▶ is held; pauses while the pointer is off the arrow (like a scrollbar).
RepeatTick() {
    p := gSt["pressed"]
    if (InStr(p, "nudge") != 1)
        return
    if (HitTest(gL, gLastXY[1], gLastXY[2]) = p)
        NudgeValue(gRepeat[1], gRepeat[2])
    SetTimer(RepeatTick, -60)
}

MouseWheel(wParam, lParam, msg, hwnd) {
    if !(gWin && DllCall("GetAncestor", "Ptr", hwnd, "UInt", 2, "Ptr") = gWin.Hwnd)   ; GA_ROOT
        return
    pt := Buffer(8), NumPut("Int", lParam << 48 >> 48, "Int", lParam << 32 >> 48, pt)   ; screen coords
    DllCall("ScreenToClient", "Ptr", gCanvas.Hwnd, "Ptr", pt)
    id := HitTest(gL, NumGet(pt, 0, "Int"), NumGet(pt, 4, "Int"))
    if (InStr(id, "track") != 1)
        return
    ; Wheel deltas add up: one step per 120 (a mouse notch); touchpads send many small deltas.
    static acc := 0, accId := ""
    if (id != accId)
        acc := 0, accId := id
    acc += wParam << 32 >> 48
    steps := acc >= 0 ? acc // 120 : -(-acc // 120)
    acc -= steps * 120
    loop Abs(steps)
        NudgeValue(TrackCode(id), steps > 0 ? 1 : -1)
    return 0
}

MouseLeave(wParam, lParam, msg, hwnd) {
    if (gCanvas && hwnd = gCanvas.Hwnd && gSt["hover"] != "") {
        gSt["hover"] := ""
        Redraw()
    }
}

DoAction(id) {
    switch id {
        case "pillNight":   SetBrightness(NIGHT)
        case "pillDay":     SetBrightness(DAY)
        case "segGrey":     ShowTestScreen("808080")
        case "segWhite":    ShowTestScreen("FFFFFF")
        case "segBlack":    ShowTestScreen("000000")
        case "segOff":      HideTestScreen()
        case "btnScreenOff": ScreenButton()
        case "btnUndo":     ApplyValues(gOpenVals)
        case "btnFactory":
            if gProfile.FactoryGains.Count
                ApplyValues(gProfile.FactoryGains)
            else
                MsgBox("To enable Factory 6500K, enter the monitor's factory red, green and blue gains in monitor-profile.ini, then reopen this window.", "Monitor Control", "Iconi Owner" gWin.Hwnd)
        case "btnOriginal": RestoreOriginal()
        case "btnSave":     SaveSettings()
        case "switchStart":
            gSt["startOn"] := !gSt["startOn"]
            Redraw()
    }
}

; ---------- Test screens ----------
ShowTestScreen(colour) {
    global gTest
    if !gTest
        gTest := Gui("-Caption +ToolWindow +AlwaysOnTop -DPIScale"), gTest.OnEvent("Escape", (*) => HideTestScreen())
    gTest.BackColor := colour
    MonitorGet(MonitorGetPrimary(), &l, &t, &r, &b)
    gTest.Show("NoActivate x" l " y" t " w" (r - l) " h" (b - t))
    WinMove(l, t, r - l, b - t, gTest)   ; first show can come out mis-sized
    ; Both windows are always-on-top; put the control window above the test screen.
    DllCall("SetWindowPos", "Ptr", gWin.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
    WinActivate(gWin)
    gSt["test"] := Map("808080", "Grey", "FFFFFF", "White", "000000", "Black")[colour]
    Redraw()
}

HideTestScreen() {
    if gTest
        gTest.Hide()
    if (gSt["test"] != "") {
        gSt["test"] := ""
        Redraw()
    }
}

; ---------- DDC/CI via dxva2.dll ----------
GetPhysicalMonitors() {
    hMons := []
    EnumProc(hMon, hdc, pRect, lParam) {
        hMons.Push(hMon)
        return true
    }
    cb := CallbackCreate(EnumProc, "F", 4)
    DllCall("user32\EnumDisplayMonitors", "Ptr", 0, "Ptr", 0, "Ptr", cb, "Ptr", 0)
    CallbackFree(cb)

    phys := []
    entry := A_PtrSize + 256   ; PHYSICAL_MONITOR = HANDLE + WCHAR[128]
    for hMon in hMons {
        count := 0
        if !DllCall("dxva2\GetNumberOfPhysicalMonitorsFromHMONITOR", "Ptr", hMon, "UInt*", &count) || !count
            continue
        buf := Buffer(count * entry, 0)
        if !DllCall("dxva2\GetPhysicalMonitorsFromHMONITOR", "Ptr", hMon, "UInt", count, "Ptr", buf)
            continue
        loop count
            phys.Push(NumGet(buf, (A_Index - 1) * entry, "Ptr"))
    }
    return phys
}

DestroyMonitors(mons) {
    for h in mons
        DllCall("dxva2\DestroyPhysicalMonitor", "Ptr", h)
}

ReadVcp(code) {
    mons := GetPhysicalMonitors()
    if !mons.Length
        return -1
    cur := 0, mx := 0
    ok := DllCall("dxva2\GetVCPFeatureAndVCPFeatureReply", "Ptr", mons[1], "UChar", code, "Ptr", 0, "UInt*", &cur, "UInt*", &mx)
    DestroyMonitors(mons)
    return ok ? cur : -1
}

WriteVcps(vals, firstOnly := false) {
    mons := GetPhysicalMonitors()
    for code, v in vals {
        for h in mons {
            DllCall("dxva2\SetVCPFeature", "Ptr", h, "UChar", code, "UInt", v)
            ; Calibration and backups belong to the first monitor, where values are read.
            if (firstOnly || (code != 0x10 && code != 0x12))
                break
        }
    }
    DestroyMonitors(mons)
}

; ---------- Brightness popup ----------
ShowPopup(text, pct) {
    global gPopup, gText, gBar, gAlpha
    if !gPopup {
        gPopup := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x20")   ; E0x20 = click-through
        gPopup.BackColor := "282828"          ; same as the window's panels
        gPopup.MarginX := 16, gPopup.MarginY := 10
        gPopup.SetFont("s12 cE6E6E6", "Segoe UI")
        gText := gPopup.AddText("w240 Center", text)
        gBar := gPopup.AddProgress("w240 h6 c4FC3F7 Background4A4A4A", pct)
        ; Rounded corners (Windows 11): DWMWA_WINDOW_CORNER_PREFERENCE = DWMWCP_ROUND
        DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", gPopup.Hwnd, "Int", 33, "Int*", 2, "Int", 4)
    }
    gText.Value := text
    gBar.Value := pct
    gAlpha := 235
    MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
    gPopup.Show("NoActivate Hide AutoSize")
    WinGetPos(, , &w, &h, gPopup)
    WinSetTransparent(gAlpha, gPopup)
    px := r - w - 24, py := b - h - 24
    ; If the Monitor Control window is on screen (not minimised), sit just above it instead of covering it.
    if (gWin && DllCall("IsWindowVisible", "Ptr", gWin.Hwnd) && WinGetMinMax(gWin) != -1) {
        WinGetPos(&wx, &wy, &ww, , gWin)
        px := wx + ww - w, py := Max(t, wy - h - 12)
    }
    global gPopBase
    gPopBase := [px, py, w, h]
    py := StackedY(px, py, w, h)
    WinMove(px, py, , , gPopup)
    gPopup.Show("NoActivate")
    SetTimer(FadeStep, 0)
    SetTimer(StartFade, -POPUP_MS)
    SetTimer(RestackPopup, 100)   ; a notification can appear while the bubble is up
}

; Moves the bubble above other apps' notifications in its way.
StackedY(px, py, w, h) {
    ours := ProcessExist()
    loop 10 {
        moved := false
        for hw in WinGetList() {
            try {
                ; cheapest checks first: visible, always-on-top (WS_EX_TOPMOST), not ours
                if !DllCall("IsWindowVisible", "Ptr", hw)
                    continue
                if !(DllCall("GetWindowLongPtr", "Ptr", hw, "Int", -20, "Ptr") & 0x8)
                    continue
                if (WinGetPID(hw) = ours)
                    continue
                cls := WinGetClass(hw)
                if (cls = "Shell_TrayWnd" || cls = "Shell_SecondaryTrayWnd" || WinGetMinMax(hw) = -1)
                    continue
                WinGetPos(&x, &y, &ww, &hh, hw)
                if (ww < 40 || hh < 30 || ww > 1000 || hh > 700)    ; ignore tiny bits and big overlays
                    continue
                if (x < px + w && x + ww > px && y < py + h && y + hh > py) {   ; overlaps the bubble
                    py := y - h - 12
                    moved := true
                }
            }
        }
        if !moved
            break
    }
    return Max(0, py)
}

RestackPopup() {
    if !(gPopup && DllCall("IsWindowVisible", "Ptr", gPopup.Hwnd)) {
        SetTimer(RestackPopup, 0)
        return
    }
    b := gPopBase
    y := StackedY(b[1], b[2], b[3], b[4])
    WinGetPos(&cx, &cy, , , gPopup)
    if (y != cy)
        WinMove(b[1], y, , , gPopup)
}

StartFade() => SetTimer(FadeStep, 30)

FadeStep() {
    global gAlpha
    gAlpha -= 40
    if (gAlpha <= 0) {
        SetTimer(FadeStep, 0)
        gPopup.Hide()
        return
    }
    WinSetTransparent(gAlpha, gPopup)
}
