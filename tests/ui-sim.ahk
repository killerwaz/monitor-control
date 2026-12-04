; Integration test: sends real mouse messages to the running Monitor Control window
; and reads the monitor back over DDC/CI. Restores the original values at the end.
; Needs: one DDC/CI monitor, this checkout's app running with its window open
; (brightness.ahk show), and the mouse left alone while it runs:
; with a slider pressed the app captures the mouse, so a real mouse move (button up) ends the simulated press.
#Warn All, StdOut
#Warn LocalSameAsGlobal, Off
global MC_TEST := true
Suspend true
OnError((e, *) => (FileAppend("ERROR " e.Message " " e.Extra " (line " e.Line ")`n", "*", "UTF-8"), Restore(), ExitApp(2)))
#Include %A_ScriptDir%\..\brightness.ahk
DetectHiddenWindows true

global gPass := 0, gFail := 0, gOut := "", gOrig := Map(), gCv := 0, gLay := Layout(A_ScreenDPI / 96)
global gLnk0 := FileExist(STARTUP_LNK) ? 1 : 0     ; Startup shortcut state before the test
Eq(name, got, want) {
    global gPass, gFail, gOut
    if (got = want)
        gPass++
    else
        gFail++, gOut .= "FAIL " name ": got [" got "] want [" want "]`n"
}
Restore() {
    if gOrig.Count
        WriteVcps(gOrig)
    ; The switch test changes the Startup shortcut; always put it back as it was.
    SplitPath(A_ScriptDir, , &appDir)          ; parent of tests = the app folder
    if (gLnk0 = 1 && !FileExist(STARTUP_LNK))
        FileCreateShortcut(A_AhkPath, STARTUP_LNK, appDir, '"' appDir '\brightness.ahk"', "Monitor Control")
    else if (gLnk0 = 0 && FileExist(STARTUP_LNK))
        FileDelete(STARTUP_LNK)
}
Lp(x, y) => ((Round(y) & 0xFFFF) << 16) | (Round(x) & 0xFFFF)
Down(x, y) => (PostMessage(0x201, 1, Lp(x, y), gCv), Sleep(40))
Move(x, y) => (PostMessage(0x200, 1, Lp(x, y), gCv), Sleep(40))
Up(x, y) => (PostMessage(0x202, 0, Lp(x, y), gCv), Sleep(40))
Click(id) {
    r := gLay[id], x := r.x + r.w // 2, y := r.y + r.h // 2
    Down(x, y), Up(x, y)
}
; DDC/CI reads occasionally fail right after a write; retry a few times (test only).
Vcp(code) {
    loop 5 {
        v := ReadVcp(code)
        if (v >= 0)
            return v
        Sleep 150
    }
    return -1
}
Settle() {
    Sleep 250                       ; batched writes go out after 60 ms; give the monitor time
}

hwin := WinExist("Monitor Control ahk_class AutoHotkeyGUI")
if !hwin {
    FileAppend("Monitor Control window not found`n", "*")
    ExitApp(3)
}
appPid := WinGetPID(hwin)
SplitPath(A_ScriptDir, , &appDir)
if !WinExist(appDir "\brightness.ahk - AutoHotkey ahk_class AutoHotkey ahk_pid " appPid) {
    FileAppend("Open the app from the same checkout as this test.`n", "*")
    ExitApp(3)
}
mons := GetPhysicalMonitors()
DestroyMonitors(mons)
if mons.Length != 1 {
    FileAppend("The hardware test needs exactly one monitor so it can restore the original settings.`n", "*")
    ExitApp(3)
}
profile := ReadColourProfile(appDir "\monitor-profile.ini")
SETTINGS_FILE := appDir "\settings.ini"
NIGHT := ReadSetting("Night", 30), STEP := ReadSetting("Step", 5)
for h in WinGetControlsHwnd(hwin)
    if (WinGetClass(h) = "Static")
        gCv := h
for code in [0x10, 0x12, 0x16, 0x18, 0x1A] {
    before := Vcp(code)
    if (before < 0) {
        FileAppend("Couldn't read the original monitor settings; hardware test skipped.`n", "*")
        ExitApp(3)
    }
    gOrig[code] := before
}
edits := []
for h in WinGetControlsHwnd(hwin)
    if (WinGetClass(h) = "Edit")
        edits.Push(h)                       ; Night, Day, Step in creation order

; On open, keyboard focus is not in a number box (no highlighted Night value)
focusCls := ""
try focusCls := WinGetClass(ControlGetFocus(hwin))
Eq("no edit focused on open", focusCls != "Edit", true)

; Click on the Contrast track at 60 %
r := gLay["track12"], Down(r.x + r.w * 0.6, r.y + r.h // 2), Up(r.x + r.w * 0.6, r.y + r.h // 2), Settle()
Eq("click contrast track 60", Vcp(0x12), 60)

; Drag Contrast from 60 % past the right end, release outside
Down(r.x + r.w * 0.6, r.y + r.h // 2), Move(r.x + r.w * 0.8, r.y), Move(r.x + r.w + 80, r.y + 60), Up(r.x + r.w + 80, r.y + 60), Settle()
Eq("drag contrast past end", Vcp(0x12), 100)

; Nudge left on Contrast: 100 -> 99
Click("nudgeL12"), Settle()
Eq("nudge contrast left", Vcp(0x12), 99)

; Night pill
Click("pillNight"), Settle()
Eq("night pill", Vcp(0x10), NIGHT)

; Wheel up over Green: +1
g0 := Vcp(0x18), r := gLay["track18"]
pt := Buffer(8), NumPut("Int", r.x + r.w // 2, "Int", r.y + r.h // 2, pt), DllCall("ClientToScreen", "Ptr", gCv, "Ptr", pt)
SendMessage(0x20A, 120 << 16, ((NumGet(pt, 4, "Int") & 0xFFFF) << 16) | (NumGet(pt, 0, "Int") & 0xFFFF), gCv, , , , , 3000), Settle()
Eq("wheel green up", Vcp(0x18), Min(100, g0 + 1))

; Touchpad: small wheel deltas add up; three of 40 make one step
g1 := Vcp(0x18), wl := ((NumGet(pt, 4, "Int") & 0xFFFF) << 16) | (NumGet(pt, 0, "Int") & 0xFFFF)
loop 3
    SendMessage(0x20A, 40 << 16, wl, gCv, , , , , 3000)
Settle()
Eq("touchpad deltas add up", Vcp(0x18), Min(100, g1 + 1))

; Pressing a button and releasing elsewhere does nothing
b0 := Vcp(0x10), r := gLay["pillDay"]
Down(r.x + 4, r.y + 4), Up(r.x - 200, r.y + 200), Settle()
Eq("pill cancelled by moving away", Vcp(0x10), b0)

; Final review: the release position counts even if the last mouse-move was dropped
r := gLay["track12"]
Down(r.x + r.w * 0.5, r.y + r.h // 2), Up(r.x + r.w + 80, r.y + 60), Settle()
Eq("release past end without move", Vcp(0x12), 100)

; Final review: a move with the button no longer down ends a drag whose button-up was lost
Down(r.x + r.w * 0.4, r.y + r.h // 2), Settle()
PostMessage(0x200, 0, Lp(r.x + r.w * 0.7, r.y + r.h // 2), gCv), Sleep(40), Settle()
Eq("move without button ends drag", Vcp(0x12), 40)
Up(r.x + r.w * 0.7, r.y + r.h // 2)

; Holding ▶ on Contrast repeats (one step, then every 60 ms after 400 ms)
c0 := Vcp(0x12), r := gLay["nudgeR12"]
Down(r.x + r.w // 2, r.y + r.h // 2), Sleep(900), Up(r.x + r.w // 2, r.y + r.h // 2), Settle()
Eq("hold nudge repeats", Vcp(0x12) >= Min(100, c0 + 4), true)

; Sliding off a held ◀ pauses the repeat: only the first step lands
c1 := Vcp(0x12), r := gLay["nudgeL12"]
Down(r.x + r.w // 2, r.y + r.h // 2), Move(r.x + r.w // 2, r.y - 120), Sleep(900), Up(r.x + r.w // 2, r.y - 120), Settle()
Eq("repeat pauses off the arrow", Vcp(0x12), Max(0, c1 - 1))

; Undo puts Contrast back to its value when the window opened
Click("btnUndo"), Settle()
Eq("undo contrast", Vcp(0x12), gOrig[0x12])

; The test uses the monitor owner's optional profile. An unconfigured Factory
; action should explain how to enable it and leave every gain untouched.
if profile.FactoryGains.Count {
    Click("btnFactory"), Settle()
    for code, expected in profile.FactoryGains
        Eq(Format("factory gain 0x{:02X}", code), Vcp(code), expected)
} else {
    priorGains := Map(0x16, Vcp(0x16), 0x18, Vcp(0x18), 0x1A, Vcp(0x1A))
    Click("btnFactory")
    info := WinWait("ahk_class #32770 ahk_pid " appPid, , 2)
    Eq("factory explains missing profile", info != 0, true)
    if info
        SendMessage(0x111, 1, 0, , info)  ; IDOK
    for code, expected in priorGains
        Eq(Format("unconfigured gain 0x{:02X}", code), Vcp(code), expected)
}

; Grey test screen appears, Off hides it
TestScreenUp() {
    for hw in WinGetList("ahk_pid " appPid " ahk_class AutoHotkeyGUI")
        if (WinGetTitle(hw) != "Monitor Control" && DllCall("IsWindowVisible", "Ptr", hw)) {
            WinGetPos(, , &w, , hw)
            if (w >= A_ScreenWidth)
                return true
        }
    return false
}
Click("segGrey"), Sleep(300)
Eq("grey test screen shown", TestScreenUp(), true)
Click("segOff"), Sleep(300)
Eq("off hides test screen", TestScreenUp(), false)

; Save with an empty Step box: message, nothing saved
iniBefore := FileRead(SETTINGS_FILE)
ControlSetText("", edits[3]), Click("btnSave"), Sleep(400)
dlg := WinExist("Monitor Control ahk_class #32770 ahk_pid " appPid)
Eq("empty step shows message", dlg ? InStr(WinGetText(dlg), "Step 1–50") > 0 : false, true)
if dlg
    WinClose(dlg), Sleep(200)
Eq("empty step saves nothing", FileRead(SETTINGS_FILE), iniBefore)
ControlSetText(STEP, edits[3])

; Start with Windows switch + Save toggles the startup shortcut; second round puts it back
lnk0 := FileExist(STARTUP_LNK) != ""
Click("switchStart"), Click("btnSave"), Sleep(300)
Eq("switch+save flips shortcut", FileExist(STARTUP_LNK) != "", !lnk0)
Click("switchStart"), Click("btnSave"), Sleep(300)
Eq("switch+save restores shortcut", FileExist(STARTUP_LNK) != "", lnk0)
Eq("settings unchanged after saves", FileRead(SETTINGS_FILE), iniBefore)

Restore()

; Esc closes the window
fh := ControlGetFocus(hwin) || gCv, PostMessage(0x100, 0x1B, 0x00010001, fh), Sleep(30), PostMessage(0x101, 0x1B, 0xC0010001, fh), Sleep(400)
Eq("escape closes window", DllCall("IsWindowVisible", "Ptr", hwin), 0)
FileAppend(gOut gPass " passed, " gFail " failed (monitor restored)`n", "*", "UTF-8")
ExitApp(gFail ? 1 : 0)
