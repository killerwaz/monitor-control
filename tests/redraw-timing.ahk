; Times RenderUI and Redraw in-process (own hidden-then-shown window). Does not touch the monitor.
#Warn All, StdOut
#Warn LocalSameAsGlobal, Off
global MC_TEST := true
OnError((e, *) => (FileAppend("ERROR " e.Message " " e.Extra " (line " e.Line ")`n", "*", "UTF-8"), ExitApp(2)))
#Include %A_ScriptDir%\..\brightness.ahk

Ms(f, n) {
    DllCall("QueryPerformanceFrequency", "Int64*", &fr := 0)
    DllCall("QueryPerformanceCounter", "Int64*", &t0 := 0)
    loop n
        f()
    DllCall("QueryPerformanceCounter", "Int64*", &t1 := 0)
    return Round((t1 - t0) * 1000 / fr / n, 2)
}
for code, v in Map(0x10, 50, 0x12, 50, 0x16, 48, 0x18, 49, 0x1A, 50)
    gVals[code] := v
BuildWindow(), PlaceWindow(), gWin.Show("NoActivate x0 y0")
render := Ms(() => DllCall("DeleteObject", "Ptr", RenderUI(gL, gSt)), 20)
tRedraw := Ms(Redraw, 20)
FileAppend("RenderUI: " render " ms   Redraw (render + hand to control + paint): " tRedraw " ms`n", "*")
ExitApp
