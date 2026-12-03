# Runs the unit tests with a timeout so a stuck dialog can't hang the run.
#   .\tests\run-tests.ps1          run the tests
#   .\tests\run-tests.ps1 snap     also save tests\render.png (a picture of the window)
param([string]$Arg = "")
$ahk = @(
    "$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe",
    "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $ahk) { "AutoHotkey v2 not found. Install it with: winget install AutoHotkey.AutoHotkey"; exit 4 }
$out = Join-Path $env:TEMP "mc-tests-out.txt"
$argList = @('/ErrorStdOut', "`"$PSScriptRoot\mc-tests.ahk`"")
if ($Arg) { $argList += $Arg }
$p = Start-Process $ahk -ArgumentList $argList -RedirectStandardOutput $out -PassThru -NoNewWindow
$null = $p.Handle   # keeps the exit code readable after WaitForExit
if (-not $p.WaitForExit(20000)) { Stop-Process -Id $p.Id -Force; Get-Content $out -Encoding UTF8; "TIMEOUT (killed)"; exit 3 }
Get-Content $out -Encoding UTF8
"exit=$($p.ExitCode)"
exit $p.ExitCode
