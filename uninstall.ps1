# Removes Monitor Control: stops it, deletes its shortcuts and its install folder.
# Your monitor keeps whatever brightness and colour it has now.
#
#   .\uninstall.ps1
#   .\uninstall.ps1 -InstallDir D:\Apps\MonitorControl
param([string]$InstallDir = "$env:ProgramFiles\BrightnessHotkeys")
$ErrorActionPreference = 'Stop'

Get-CimInstance Win32_Process -Filter "Name='AutoHotkey64.exe'" |
    Where-Object { $_.CommandLine -like "*$InstallDir\brightness.ahk*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

foreach ($lnk in @(
    (Join-Path ([Environment]::GetFolderPath('Startup')) 'Brightness Hotkeys.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Monitor Control.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Programs')) 'Monitor Control.lnk'))) {
    if (Test-Path $lnk) { Remove-Item $lnk; Write-Host "Removed $lnk" }
}

if (Test-Path $InstallDir) {
    try { Remove-Item $InstallDir -Recurse -Force }
    catch {
        Write-Host "Removing $InstallDir needs admin rights; Windows will ask once."
        Start-Process powershell -Verb RunAs -Wait -ArgumentList '-NoProfile', '-Command', "Remove-Item -LiteralPath '$InstallDir' -Recurse -Force"
    }
    if (-not (Test-Path $InstallDir)) { Write-Host "Removed $InstallDir" }
}
Write-Host "Monitor Control is uninstalled. AutoHotkey itself is still installed (remove it in Settings > Apps if you like)."
