# Creates the "KubunDictate" Start menu shortcut for launch_local.ps1 (#50):
# one click starts the server and the tray client, quitting the tray stops
# the server. For a PC that runs both roles. No elevation needed.
#
#   .\client\windows\install_launcher.ps1            # Start menu only
#   .\client\windows\install_launcher.ps1 -Desktop   # also on the desktop

param([switch]$Desktop)

$ErrorActionPreference = "Stop"

$clientDir = Split-Path -Parent $PSScriptRoot
$repoRoot = Split-Path -Parent $clientDir
$venvPython = Join-Path $repoRoot "venv\Scripts\python.exe"
$launcher = Join-Path $PSScriptRoot "launch_local.ps1"
$settingsDir = Join-Path $env:APPDATA "KubunDictate"
$iconPath = Join-Path $settingsDir "kubundictate.ico"

if (-not (Test-Path $venvPython)) {
    Write-Error "No venv at $venvPython -- run server\install.ps1 / client\windows\install.ps1 first."
    exit 1
}

# Shortcuts want an .ico; we ship PNGs. Pillow is already in the client venv.
New-Item -ItemType Directory -Force $settingsDir | Out-Null
$png = Join-Path $clientDir "icons\kubundictate-idle-64.png"
& $venvPython -c "from PIL import Image; import sys; Image.open(sys.argv[1]).save(sys.argv[2], sizes=[(16,16),(32,32),(48,48),(64,64)])" $png $iconPath
if ($LASTEXITCODE -ne 0) {
    Write-Warning "Couldn't make the icon; the shortcut will use the default one."
    $iconPath = $null
}

function New-Shortcut([string]$Path) {
    $shell = New-Object -ComObject WScript.Shell
    $lnk = $shell.CreateShortcut($Path)
    $lnk.TargetPath = (Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe")
    $lnk.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$launcher`""
    $lnk.WorkingDirectory = $PSScriptRoot
    $lnk.Description = "Start KubunDictate (server + tray client); quit the tray to stop the server"
    if ($iconPath) { $lnk.IconLocation = $iconPath }
    $lnk.Save()
    Write-Output "Created $Path"
}

New-Shortcut (Join-Path ([Environment]::GetFolderPath("Programs")) "KubunDictate.lnk")
if ($Desktop) {
    New-Shortcut (Join-Path ([Environment]::GetFolderPath("Desktop")) "KubunDictate.lnk")
}

# Get-ScheduledTask silently omits a SYSTEM-owned task from a non-elevated
# shell (see server\status.ps1), so ask schtasks, which says "cannot find"
# only when the task really isn't there.
# cmd /c: with ErrorActionPreference=Stop, PowerShell 5.1 turns a native
# command's stderr ("Access is denied") into a terminating error.
$taskQuery = & cmd /c 'schtasks /query /tn "KubunDictateServer" 2>&1' | Out-String
if ($taskQuery -notmatch "cannot find") {
    Write-Output ""
    Write-Output "NOTE: the boot-time 'KubunDictateServer' task is still registered, so the server"
    Write-Output "loads its model at every boot and keeps the VRAM. To go fully on-demand, run"
    Write-Output "server\uninstall_service.ps1 from an elevated PowerShell."
}
Write-Output ""
Write-Output "Done. Press Win and type KubunDictate."
