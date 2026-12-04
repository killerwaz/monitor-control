; Final check: presses the real brightness hotkeys (up, then down to undo) and captures
; the popup and the window, with the window open and then closed. Needs the app running with its window open.
#Warn All, StdOut
#Warn LocalSameAsGlobal, Off
global MC_TEST := true
OnError((e, *) => (FileAppend("ERROR " e.Message " " e.Extra " (line " e.Line ")`n", "*", "UTF-8"), ExitApp(2)))
#Include %A_ScriptDir%\..\brightness.ahk
DetectHiddenWindows true
SendLevel 1                                  ; so the app's hotkeys treat it as real input
Suspend true                                 ; this script includes the same hotkeys; let the app handle them
GdipInit()

Capture(hwnd, file) {
    WinGetPos(, , &w, &h, hwnd)
    hdc := DllCall("GetDC", "Ptr", 0, "Ptr"), mdc := DllCall("CreateCompatibleDC", "Ptr", hdc, "Ptr")
    hbm := DllCall("CreateCompatibleBitmap", "Ptr", hdc, "Int", w, "Int", h, "Ptr"), old := DllCall("SelectObject", "Ptr", mdc, "Ptr", hbm, "Ptr")
    DllCall("PrintWindow", "Ptr", hwnd, "Ptr", mdc, "UInt", 2)
    DllCall("SelectObject", "Ptr", mdc, "Ptr", old), DllCall("DeleteDC", "Ptr", mdc), DllCall("ReleaseDC", "Ptr", 0, "Ptr", hdc)
    DllCall("gdiplus\GdipCreateBitmapFromHBITMAP", "Ptr", hbm, "Ptr", 0, "Ptr*", &bmp := 0)
    clsid := Buffer(16), DllCall("ole32\CLSIDFromString", "WStr", "{557CF406-1A04-11D3-9A73-0000F81EF32E}", "Ptr", clsid)
    DllCall("gdiplus\GdipSaveImageToFile", "Ptr", bmp, "WStr", A_ScriptDir "\" file, "Ptr", clsid, "Ptr", 0)
    DllCall("gdiplus\GdipDisposeImage", "Ptr", bmp), DllCall("DeleteObject", "Ptr", hbm)
}
Popup(pid) {
    for hw in WinGetList("ahk_pid " pid " ahk_class AutoHotkeyGUI") {
        WinGetPos(, , &w, &h, hw)
        if (WinGetTitle(hw) != "Monitor Control" && DllCall("IsWindowVisible", "Ptr", hw) && w < 800)
            return hw
    }
    return 0
}
Pos(hw) => (WinGetPos(&x, &y, &w, &h, hw), x "," y " " w "x" h)

hwin := WinExist("Monitor Control ahk_class AutoHotkeyGUI"), pid := WinGetPID(hwin)
b0 := ReadVcp(0x10), out := "brightness before: " b0 "`n"

Send "^!{Up}"
Sleep 300
pop := Popup(pid)
out .= "window open: popup " (pop ? Pos(pop) : "NOT SHOWN") " | window " Pos(hwin) " | monitor " ReadVcp(0x10) "`n"
if pop
    Capture(pop, "popup-open.png")
Capture(hwin, "window-after-up.png")
Send "^!{Down}"
Sleep 1800

WinClose(hwin), Sleep(300)
out .= "window visible after close: " DllCall("IsWindowVisible", "Ptr", hwin) "`n"
Send "^!{Up}"
Sleep 300
pop := Popup(pid)
out .= "window closed: popup " (pop ? Pos(pop) : "NOT SHOWN") " | work area bottom-right expected`n"
if pop
    Capture(pop, "popup-closed.png")
Send "^!{Down}"
Sleep 400
out .= "brightness after: " ReadVcp(0x10) "`n"
FileAppend(out, "*", "UTF-8")
ExitApp
