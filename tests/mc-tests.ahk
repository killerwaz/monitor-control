; Unit tests for brightness.ahk. Run:
;   AutoHotkey64.exe /ErrorStdOut tests\mc-tests.ahk | Out-String
; Prints "N passed, M failed"; exit code 1 on any failure.
#Warn All, StdOut
global MC_TEST := true
Suspend true
OnError((e, *) => (FileAppend("ERROR " e.Message " " e.Extra " (line " e.Line ")`n", "*", "UTF-8"), ExitApp(2)))
#Include %A_ScriptDir%\..\brightness.ahk

global gPass := 0, gFail := 0, gOut := ""

Check(name, cond) {
    global gPass, gFail, gOut
    if cond
        gPass++
    else
        gFail++, gOut .= "FAIL " name "`n"
}

Eq(name, got, want) {
    global gPass, gFail, gOut
    if (got = want)
        gPass++
    else
        gFail++, gOut .= "FAIL " name ": got [" got "] want [" want "]`n"
}

; ---------- Task 1 ----------
Eq("FmtVal_unknown", FmtVal(-1), "–")
; The app calls Startup() at load; every top-level assignment must come before that call
; (the tests skip Startup, so a late one would only break the real app).
StartupOrder() {
    src := FileRead(A_ScriptDir "\..\brightness.ahk", "UTF-8")
    callAt := InStr(src, "`nif !IsSet(MC_TEST)")
    pos := 1, late := ""
    while (pos := RegExMatch(src, "m)^(?:global )?([A-Za-z_]\w*)\s*:=", &m, pos))
        late .= m.Pos > callAt ? m[1] " " : "", pos += m.Len
    return late
}
Eq("Startup_after_all_globals", StartupOrder(), "")

; ---------- Task 2: layout and helpers ----------
Ctr(r) => [r.x + r.w // 2, r.y + r.h // 2]
Inside(r, W, H) => r.x >= 0 && r.y >= 0 && r.x + r.w <= W && r.y + r.h <= H

L1 := Layout(1)
Check("Layout_order brightness above contrast", L1["track10"].y < L1["track12"].y)
Check("Layout_order panels", L1["pnlPicture"].y < L1["pnlColour"].y && L1["pnlColour"].y < L1["pnlSettings"].y)
Check("Layout_order pills on brightness line", L1["pillNight"].y < L1["track10"].y && L1["readout10"].y < L1["track10"].y)
Check("Layout_order contrast below brightness slider", L1["readout12"].y > L1["track10"].y)
Eq("Layout_fits winW", L1["winW"], 400)
Check("Layout_fits winH", L1["winH"] >= 380 && L1["winH"] <= 680)
for kid, rect in L1
    if IsObject(rect)
        Check("Layout_fits " kid, Inside(rect, L1["winW"], L1["winH"]))
L15 := Layout(1.5)
Check("Layout_scales track10.w", Abs(L15["track10"].w - Round(L1["track10"].w * 1.5)) <= 1)
Check("Layout_scales winW", Abs(L15["winW"] - 600) <= 1)

TR := {x: 100, y: 0, w: 200, h: 10}
Eq("SliderValueAt 0", SliderValueAt(100, TR), 0)
Eq("SliderValueAt 50", SliderValueAt(200, TR), 50)
Eq("SliderValueAt 100", SliderValueAt(300, TR), 100)
Eq("SliderValueAt_clamps low", SliderValueAt(20, TR), 0)
Eq("SliderValueAt_clamps high", SliderValueAt(900, TR), 100)

cc := Ctr(L1["pillDay"]), Eq("HitTest pillDay", HitTest(L1, cc[1], cc[2]), "pillDay")
cc := Ctr(L1["track16"]), Eq("HitTest track16", HitTest(L1, cc[1], cc[2]), "track16")
Eq("HitTest track16 slack", HitTest(L1, cc[1], L1["track16"].y - 6), "track16")
Eq("HitTest panel caption", HitTest(L1, L1["pnlColour"].x + 20, L1["pnlColour"].y + 8), "")
cc := Ctr(L15["btnSave"]), Eq("HitTest scaled btnSave", HitTest(L15, cc[1], cc[2]), "btnSave")
; Turn screen off: a bar across the top, as wide as the panels, clickable everywhere (also on its labels)
cc := Ctr(L15["btnScreenOff"]), Eq("HitTest btnScreenOff", HitTest(L15, cc[1], cc[2]), "btnScreenOff")
Check("Screen off bar above the Picture panel", L1["btnScreenOff"].y + L1["btnScreenOff"].h < L1["pnlPicture"].y)
Eq("Screen off bar as wide as the panels", L1["btnScreenOff"].x " " L1["btnScreenOff"].w, L1["pnlPicture"].x " " L1["pnlPicture"].w)
for lbl in ["tScreenIcon", "tScreenOff", "tScreenKey"]
    cc := Ctr(L15[lbl]), Eq("Click on " lbl, HitTest(L15, cc[1], cc[2]), "btnScreenOff")
; Small fixes: arrows get the same vertical click margin as tracks; the knob never covers an arrow
cc := Ctr(L15["nudgeL10"]), Eq("HitTest nudge slack", HitTest(L15, cc[1], L15["nudgeL10"].y - 9), "nudgeL10")
KnobClear(L) {
    S := L["S"]
    for c in ["10", "12"] {
        t := L["track" c], nl := L["nudgeL" c], nr := L["nudgeR" c]
        Check("knob clear of left arrow " c, t.x - 11 * S >= nl.x + nl.w)
        Check("knob clear of right arrow " c, t.x + t.w + 11 * S <= nr.x)
    }
}
KnobClear(L1), KnobClear(L15)

Eq("ActivePreset night", ActivePreset(30, 30, 70), "night")
Eq("ActivePreset day", ActivePreset(70, 30, 70), "day")
Eq("ActivePreset none", ActivePreset(50, 30, 70), "")

Eq("Nudged_unknown", Nudged(-1, 1), -1)
Eq("Nudged top", Nudged(100, 1), 100)
Eq("Nudged bottom", Nudged(0, -1), 0)
Eq("Nudged step", Nudged(47, 1), 48)

Eq("ValidSettings ok", ValidSettings("30", "70", "5"), true)
Eq("ValidSettings empty", ValidSettings("", "70", "5"), false)
Eq("ValidSettings day>100", ValidSettings("30", "101", "5"), false)
Eq("ValidSettings step 0", ValidSettings("30", "70", "0"), false)

ColourProfileChecks() {
    ; A unique disposable fixture keeps the developer's profile out of the unit tests.
    path := A_Temp "\monitor-control-profile-" DllCall("GetCurrentProcessId") "-" A_TickCount ".ini"
    try {
        profile := ReadColourProfile(path)
        Eq("missing profile preserves mode", profile.UserPreset, -1)
        Eq("missing profile has no factory gains", profile.FactoryGains.Count, 0)

        IniWrite("0", path, "Colour", "UserPreset")
        IniWrite("0", path, "Colour", "FactoryRed")
        IniWrite("50", path, "Colour", "FactoryGreen")
        profile := ReadColourProfile(path)
        Eq("zero is a valid preset", profile.UserPreset, 0)
        Eq("partial gains are ignored", profile.FactoryGains.Count, 0)

        IniWrite("255", path, "Colour", "UserPreset")
        IniWrite("100", path, "Colour", "FactoryBlue")
        profile := ReadColourProfile(path)
        Eq("maximum preset", profile.UserPreset, 255)
        Eq("complete gains", profile.FactoryGains.Count, 3)
        Eq("factory red channel", profile.FactoryGains[0x16], 0)
        Eq("factory green channel", profile.FactoryGains[0x18], 50)
        Eq("factory blue channel", profile.FactoryGains[0x1A], 100)

        for invalid in ["invalid", "-1", "256", "1.5"] {
            IniWrite(invalid, path, "Colour", "UserPreset")
            profile := ReadColourProfile(path)
            Eq("invalid preset " invalid, profile.UserPreset, -1)
            Eq("factory profile independent of preset", profile.FactoryGains.Count, 3)
        }
        for invalid in ["invalid", "-1", "101", "2.5"] {
            IniWrite(invalid, path, "Colour", "FactoryGreen")
            profile := ReadColourProfile(path)
            Eq("invalid gain disables whole set " invalid, profile.FactoryGains.Count, 0)
        }
    } finally {
        if FileExist(path)
            FileDelete(path)
    }
}
ColourProfileChecks()

; Screen-off hotkey: any key wakes the screen, so on a dark screen Ctrl wakes it before P arrives.
; A press while it's off, or just after it woke, must not switch it off again.
Eq("IsWakePress screen on for a while", IsWakePress(true, 60000), false)
Eq("IsWakePress screen off", IsWakePress(false, 60000), true)
Eq("IsWakePress just woke", IsWakePress(true, 200), true)
; Windows' screen on/off messages (POWERBROADCAST_SETTING: GUID, length, 0 off / 1 on / 2 dimmed).
ScreenMsg(state, guid1 := 0x6FE69556) {
    pbs := Buffer(24, 0)
    NumPut("UInt", guid1, pbs), NumPut("UInt", 4, "UInt", state, pbs, 16)
    PowerBroadcast(0x8013, pbs.Ptr, 0x218, 0)
}
ScreenChecks() {
    ScreenMsg(1), Eq("Screen on at start isn't a wake-up", gWokeAt, 0)
    ScreenMsg(0), Eq("Screen off noticed", gScreenOn, false)
    ScreenMsg(1, 0x12345678), Eq("Other power messages ignored", gScreenOn, false)
    ScreenMsg(1), Eq("Screen on noticed", gScreenOn, true)
    Check("Wake-up time noted", A_TickCount - gWokeAt < 1000)
    woke := gWokeAt
    Sleep 30
    ScreenMsg(2), ScreenMsg(1), Eq("Dimming isn't a wake-up", gWokeAt, woke)
}
ScreenChecks()
; Last line of the tray tip: if the tip is too long, Windows cuts this off.
UpdateTrayTip()
Eq("Tray tip shows the power hotkey", SubStr(A_IconTip, -25), "Ctrl+Alt+P: screen on/off")

; ---------- Task 3: renderer ----------
BmpInfo(hbm, x := -1, y := -1) {
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm, "Ptr", 0, "Ptr*", &bmp := 0)
    if (x < 0) {
        DllCall("gdiplus\GdipGetImageWidth", "Ptr", bmp, "UInt*", &w := 0)
        DllCall("gdiplus\GdipGetImageHeight", "Ptr", bmp, "UInt*", &h := 0)
        res := [w, h]
    } else {
        DllCall("gdiplus\GdipBitmapGetPixel", "Ptr", bmp, "Int", x, "Int", y, "UInt*", &argb := 0)
        res := argb
    }
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp)
    return res
}
Near(a, b) {
    loop 3 {
        sh := (A_Index - 1) * 8
        if Abs(((a >> sh) & 0xFF) - ((b >> sh) & 0xFF)) > 8
            return false
    }
    return true
}
PixEq(name, hbm, x, y, want) {
    got := BmpInfo(hbm, Round(x), Round(y))
    Check(name " got " Format("{:06X}", got & 0xFFFFFF) " want " Format("{:06X}", want & 0xFFFFFF), Near(got, want))
}
AtPct(r, pct) => r.x + r.w * pct / 100
MidY(r) => r.y + r.h / 2

GdipInit()
ST := Map("vals", Map(0x10, 30, 0x12, 50, 0x16, 60), "hover", "", "pressed", "", "test", ""
    , "startOn", false, "saved", false, "night", 30, "day", 70)
HB := RenderUI(L15, ST)
sz := BmpInfo(HB)
Eq("Render_size w", sz[1], L15["winW"])
Eq("Render_size h", sz[2], L15["winH"])
PixEq("Render_brightFill fill", HB, AtPct(L15["track10"], 15), MidY(L15["track10"]), THEME["accent"])
PixEq("Render_brightFill empty", HB, AtPct(L15["track10"], 80), MidY(L15["track10"]), THEME["track"])
PixEq("Render_redFill", HB, AtPct(L15["track16"], 20), MidY(L15["track16"]), THEME["red"])
PixEq("Render_unknown", HB, AtPct(L15["track18"], 20), MidY(L15["track18"]), THEME["track"])
PixEq("Render_pill night active", HB, L15["pillNight"].x + 9, MidY(L15["pillNight"]), THEME["accent"])
PixEq("Render_pill day idle", HB, L15["pillDay"].x + 9, MidY(L15["pillDay"]), THEME["btn"])
PixEq("Render_bg window", HB, 2, 2, THEME["win"])
PixEq("Render_bg panel", HB, L15["pnlColour"].x + 7, MidY(L15["pnlColour"]), THEME["panel"])
PixEq("Render_seg off active", HB, L15["segOff"].x + 6, L15["segOff"].y + 6, THEME["accent"])
ST["hover"] := "btnUndo"
HB2 := RenderUI(L15, ST)
PixEq("Render_hover outline button", HB2, L15["btnUndo"].x + 6, L15["btnUndo"].y + 6, Shade(THEME["btn"], 12))
PixEq("Render_screen off bar red", HB2, AtPct(L15["btnScreenOff"], 60), MidY(L15["btnScreenOff"]), THEME["red"])
PixEq("Render_no hover neighbour", HB2, L15["btnFactory"].x + 6, L15["btnFactory"].y + 6, THEME["panel"])
DllCall("DeleteObject", "Ptr", HB2), ST["hover"] := ""
DllCall("DeleteObject", "Ptr", HB)

; ---------- Task 6: popup ----------
PopupChecks() {
    ShowPopup("Brightness 50%", 50)
    Eq("Popup_bg", gPopup.BackColor, "282828")
    DllCall("dwmapi\DwmGetWindowAttribute", "Ptr", gPopup.Hwnd, "Int", 33, "Int*", &corner := -1, "Int", 4)
    Eq("Popup_round_corners", corner, 2)
    gPopup.Hide()
}
PopupChecks()

; Flicker: the drawing's control must fill with an empty brush, so a redraw only copies the image
; (a real brush gets painted first and can show for a frame).
CanvasBrushChecks() {
    global gWin
    BuildWindow()
    hdc := DllCall("GetDC", "Ptr", gCanvas.Hwnd, "Ptr")
    br := SendMessage(0x138, hdc, gCanvas.Hwnd, gWin)      ; WM_CTLCOLORSTATIC, as the control asks it
    DllCall("ReleaseDC", "Ptr", gCanvas.Hwnd, "Ptr", hdc)
    Eq("Canvas_fill_brush_empty", br, DllCall("GetStockObject", "Int", 5, "Ptr"))   ; NULL_BRUSH
    gWin.Destroy(), gWin := 0
}
CanvasBrushChecks()

if (A_Args.Length && A_Args[1] = "snap")
    Snap()

Snap() {
    ; Render only the app canvas. The live window supplies the three Edit controls.
    L := Layout(1.25)
    demo := Map("vals", Map(0x10, 70, 0x12, 50, 0x16, 40, 0x18, 50, 0x1A, 60)
        , "startOn", false, "night", 30, "day", 70, "hover", "", "pressed", "", "test", "", "saved", false)
    hbm2 := RenderUI(L, demo)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm2, "Ptr", 0, "Ptr*", &bmp := 0)
    DllCall("gdiplus\GdipGetImageGraphicsContext", "Ptr", bmp, "Ptr*", &g := 0)
    DllCall("gdiplus\GdipSetTextRenderingHint", "Ptr", g, "Int", 5)
    for field, value in Map("edNight", demo["night"], "edDay", demo["day"], "edStep", 5)
        DrawTextIn(g, L[field], String(value), 13 * L["S"], THEME["text"], false, 1)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("gdiplus\GdipBitmapSetResolution", "Ptr", bmp, "Float", 96, "Float", 96)
    clsid := Buffer(16), DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid)
    status := DllCall("gdiplus\GdipSaveImageToFile", "Ptr", bmp, "WStr", A_ScriptDir "\render.png", "Ptr", clsid, "Ptr", 0)
    Eq("documentation PNG saved", status, 0)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp), DllCall("DeleteObject", "Ptr", hbm2)
}

; ---------- Summary ----------
FileAppend(gOut gPass " passed, " gFail " failed`n", "*", "UTF-8")
ExitApp(gFail ? 1 : 0)
