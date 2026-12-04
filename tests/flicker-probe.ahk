; Flicker probe: redraws a test copy of the window 600 times (hover switching between two buttons)
; and samples the screen at a spot of panel padding after each redraw. The spot must always show
; the panel colour (282828); anything else is a flicker frame (the control's background fill showing).
; Does not touch the monitor.
#Warn All, StdOut
#Warn LocalSameAsGlobal, Off
global MC_TEST := true
OnError((e, *) => (FileAppend("ERROR " e.Message " " e.Extra " (line " e.Line ")`n", "*", "UTF-8"), ExitApp(2)))
#Include %A_ScriptDir%\..\brightness.ahk
CoordMode "Pixel", "Screen"

for code, v in Map(0x10, 50, 0x12, 50, 0x16, 48, 0x18, 49, 0x1A, 50)
    gVals[code] := v
BuildWindow(), PlaceWindow(), gWin.Show("NoActivate x40 y40")
Sleep 300
pt := Buffer(8), NumPut("Int", gL["pnlColour"].x + 7, "Int", gL["pnlColour"].y + gL["pnlColour"].h // 2, pt)
DllCall("ClientToScreen", "Ptr", gCanvas.Hwnd, "Ptr", pt)
x := NumGet(pt, 0, "Int"), y := NumGet(pt, 4, "Int")
hits := 0, n := 600, seen := ""
loop n {
    gSt["hover"] := Mod(A_Index, 2) ? "btnUndo" : "btnFactory"
    Redraw()
    c := PixelGetColor(x, y)
    if Abs((c >> 16) - 0x28) > 6 || Abs(((c >> 8) & 0xFF) - 0x28) > 6 || Abs((c & 0xFF) - 0x28) > 6 {
        hits++
        if !InStr(seen, c)
            seen .= c " "
    }
}
FileAppend("redraws: " n ", flicker frames seen: " hits (hits ? " (colours: " seen ")" : "") ", settled: " PixelGetColor(x, y) "`n", "*")
ExitApp(hits ? 1 : 0)
