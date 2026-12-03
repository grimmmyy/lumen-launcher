<#
.SYNOPSIS
  Sets up Lumen on a Fire TV from a Windows computer, in one go.

.EXAMPLE
  ./tools/setup.ps1 -Device 192.168.1.50
  ./tools/setup.ps1 -Device 192.168.1.50 -Apk lumen.apk
  ./tools/setup.ps1 -Device 192.168.1.50 -Settings lumen-settings.json

.NOTES
  Needs ADB (Android platform-tools) and, on the TV, Settings > My Fire TV >
  Developer options > ADB debugging. The first time, the TV asks whether to
  allow this computer: choose Allow.
  Settings backup: -Settings restores a file from this computer. Otherwise a fresh
  install restores /sdcard/Lumen/lumen-settings.json, or the newest backup in Download.
  Steps: install (with -Apk), restore settings, Home button, Now Playing, wallpaper access, then open Lumen
  and compile it ahead of time. Each step says what it did. Safe to run again.
#>
param(
    [Parameter(Mandatory = $true)][string]$Device,
    [string]$Apk = '',
    [string]$Settings = ''
)

$ErrorActionPreference = 'Stop'
$pkg = 'io.github.grimmmyy.lumen'
$service = "$pkg/$pkg.HomeWatcherService"
if ($Device -notmatch ':') { $Device = "${Device}:5555" }

function Step([string]$what) { Write-Host "- $what" -ForegroundColor Cyan }
# adb prints harmless warnings on stderr (e.g. "Activity not started..."), which Windows
# PowerShell 5.1 would turn into terminating errors here; keep them as text instead.
function Shell([string]$cmd) {
    $ErrorActionPreference = 'Continue'
    (adb -s $Device shell $cmd 2>&1 | ForEach-Object { "$_" } | Out-String).Trim()
}

Step "Connecting to $Device (choose Allow on the TV if it asks)"
adb connect $Device | Out-Host
if ((adb -s $Device get-state 2>$null) -ne 'device') { throw "Couldn't connect to $Device. Is ADB debugging on?" }

$fresh = -not (Shell "pm path $pkg")

if ($Apk) {
    Step "Installing $Apk"
    adb -s $Device install -r $Apk | Out-Host
}
if (-not (Shell "pm path $pkg")) { throw "Lumen isn't installed. Run again with -Apk path\to\lumen.apk." }

$data = ''
if ($Settings) {
    $data = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $Settings).ProviderPath))
} elseif ($fresh) {
    $backup = Shell 'ls /sdcard/Lumen/lumen-settings.json 2>/dev/null || ls -t /sdcard/Download/lumen-settings*.json 2>/dev/null | head -n 1'
    if ($backup) { $data = (Shell "base64 '$backup'") -replace '\s', '' }
}
if ($data) {
    Step 'Restoring your settings backup'
    $result = Shell "am broadcast --include-stopped-packages -n $pkg/$pkg.RestoreReceiver --es data $data"
    if ($result -match 'result=1\b') { Write-Host '  restored' }
    else { Write-Warning "Settings were not restored (needs a newer Lumen, or the file isn't a Lumen backup)." }
}

Step 'Home button: opens Lumen'
$current = Shell 'settings get secure enabled_accessibility_services'
if ($current -and $current -ne 'null' -and $current -match [regex]::Escape($service)) {
    Write-Host '  already on'
} else {
    $list = if ($current -and $current -ne 'null') { "${current}:$service" } else { $service }
    Shell "settings put secure enabled_accessibility_services '$list'" | Out-Null
    Shell 'settings put secure accessibility_enabled 1' | Out-Null
    Write-Host '  turned on'
}

Step 'Now Playing: let Lumen see media players (not notifications)'
Shell "cmd notification allow_listener $pkg/$pkg.NowPlayingService" | Out-Null

Step 'Recent from anywhere: usage access (when apps were last used, app sizes)'
Shell "appops set $pkg GET_USAGE_STATS allow" | Out-Null

Step 'Updates: allow Lumen to install new versions (it always asks first)'
Shell "appops set $pkg REQUEST_INSTALL_PACKAGES allow" | Out-Null

Step 'Wallpapers: allow Lumen to read /sdcard/Lumen/wallpapers'
Shell "pm grant $pkg android.permission.READ_EXTERNAL_STORAGE" | Out-Null

Step 'Opening Lumen, then compiling it ahead of time (about 20 seconds)'
Shell 'input keyevent KEYCODE_WAKEUP' | Out-Null
Shell "am start -n $pkg/.MainActivity" | Out-Null
# Lumen hands its baseline profile to Android a few seconds after it starts.
Start-Sleep 12
Shell "cmd package compile -m speed-profile -f $pkg" | Out-Host

Write-Host ''
Write-Host 'Done. Press Home on the remote: Lumen opens. Lumen > Setup shows the status of each step.' -ForegroundColor Green
