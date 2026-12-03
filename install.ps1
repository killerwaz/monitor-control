# Installs Monitor Control for the current user.
#
#   .\install.ps1                      install to C:\Program Files\BrightnessHotkeys
#   .\install.ps1 -InstallAutoHotkey   also install AutoHotkey v2 with winget if it's missing
#   .\install.ps1 -InstallDir D:\Apps\MonitorControl
#
# What it does:
#   1. Finds AutoHotkey v2 (or installs it with -InstallAutoHotkey).
#   2. Copies brightness.ahk to the install folder. Program Files needs admin once; you get
#      Modify rights on that one folder so settings save and you can edit the script later.
#   3. Saves your monitor's current settings to monitor-settings-original.json (first install
#      only), which the window's "Original" button restores.
#   4. Creates shortcuts: Startup (runs at login), Desktop and Start menu ("Monitor Control").
#   5. Starts the app.
param(
    [string]$InstallDir = "$env:ProgramFiles\BrightnessHotkeys",
    [switch]$InstallAutoHotkey,
    [string]$ForUser = $env:USERNAME    # set by the elevated relaunch; don't pass it yourself
)
$ErrorActionPreference = 'Stop'
$src = $PSScriptRoot

function Find-AutoHotkey {
    @("$env:LOCALAPPDATA\Programs\AutoHotkey\v2\AutoHotkey64.exe",
      "$env:ProgramFiles\AutoHotkey\v2\AutoHotkey64.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
}

function Test-Writable($dir) {
    try {
        New-Item -ItemType Directory -Force $dir | Out-Null
        $probe = Join-Path $dir ".write-test"
        [IO.File]::WriteAllText($probe, "x"); Remove-Item $probe
        return $true
    } catch { return $false }
}

# 1. AutoHotkey v2
$ahk = Find-AutoHotkey
if (-not $ahk -and $InstallAutoHotkey) {
    winget install --id AutoHotkey.AutoHotkey --exact --scope user --silent --accept-package-agreements --accept-source-agreements
    $ahk = Find-AutoHotkey
}
if (-not $ahk) {
    Write-Host "AutoHotkey v2 is required. Install it with:" -ForegroundColor Yellow
    Write-Host "  winget install AutoHotkey.AutoHotkey"
    Write-Host "or run this script again with -InstallAutoHotkey."
    exit 1
}

# 2. Copy the app (relaunch elevated if the folder needs admin)
if (-not (Test-Writable $InstallDir)) {
    Write-Host "The install folder needs admin rights; Windows will ask once."
    $elevArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-InstallDir', "`"$InstallDir`"", '-ForUser', $env:USERNAME)
    $p = Start-Process powershell -Verb RunAs -ArgumentList $elevArgs -Wait -PassThru
    exit $p.ExitCode
}

# Stop a running copy so the file can be replaced.
Get-CimInstance Win32_Process -Filter "Name='AutoHotkey64.exe'" |
    Where-Object { $_.CommandLine -like "*$InstallDir\brightness.ahk*" } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

Copy-Item (Join-Path $src 'brightness.ahk') $InstallDir -Force
icacls $InstallDir /grant "${ForUser}:(OI)(CI)M" | Out-Null
Write-Host "Copied brightness.ahk to $InstallDir"

# 3. Back up the monitor's current settings (once)
$backup = Join-Path $InstallDir 'monitor-settings-original.json'
if (-not (Test-Path $backup)) {
    & (Join-Path $src 'tools\ddc.ps1') backup $backup | Out-Null
    if (Test-Path $backup) { Write-Host "Saved your monitor's current settings to $backup" }
    else { Write-Host "Couldn't read the monitor over DDC/CI. Turn DDC/CI on in its menu; 'Original' won't work until a backup exists." -ForegroundColor Yellow }
}

# 4. Shortcuts
$script = Join-Path $InstallDir 'brightness.ahk'
$shell = New-Object -ComObject WScript.Shell
function New-Shortcut($path, $arguments) {
    $s = $shell.CreateShortcut($path)
    $s.TargetPath = $ahk
    $s.Arguments = $arguments
    $s.WorkingDirectory = $InstallDir
    $s.IconLocation = "$env:WINDIR\System32\dccw.exe,0"
    $s.Description = 'Brightness, colour and settings for your monitor'
    $s.Save()
}
New-Shortcut (Join-Path ([Environment]::GetFolderPath('Startup')) 'Brightness Hotkeys.lnk') "`"$script`""
New-Shortcut (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Monitor Control.lnk') "`"$script`" show"
New-Shortcut (Join-Path ([Environment]::GetFolderPath('Programs')) 'Monitor Control.lnk') "`"$script`" show"
Write-Host "Created Startup, Desktop and Start menu shortcuts"

# 5. Start it
Start-Process $ahk -ArgumentList "`"$script`""
Write-Host "Monitor Control is running. Ctrl+Alt+C or a click on the tray icon opens the window." -ForegroundColor Green
