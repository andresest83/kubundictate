# One-click launcher for a PC that runs both roles (#50): starts the server
# if it isn't up, waits until it's ready, starts the tray client, and when
# the tray client quits, stops the server again so its model stops holding
# VRAM. This is what the "KubunDictate" Start menu shortcut runs (made by
# install_launcher.ps1); no elevation needed.
#
# A server that was already running when we got here (the always-on
# Scheduled Task from server\install_service.ps1, or a manual
# server\start.bat) is used but left running on quit -- we only stop what
# we started.

$ErrorActionPreference = "Stop"

$clientDir = Split-Path -Parent $PSScriptRoot
$repoRoot = Split-Path -Parent $clientDir
$serverDir = Join-Path $repoRoot "server"
$serverLauncher = Join-Path $serverDir "start_hidden.bat"
$serverLog = Join-Path $serverDir "kubundictate.log"
$configPath = Join-Path $serverDir "config.bat"
$pythonw = Join-Path $repoRoot "venv\Scripts\pythonw.exe"
$trayScript = Join-Path $clientDir "tray_client.py"

# How long to wait for the server. Normally ~5 s; the first run of a model
# also downloads its weights (GBs), so be generous before giving up.
$readyTimeoutSec = 600

Add-Type -AssemblyName System.Windows.Forms
function Show-Error([string]$Message) {
    [void][Windows.Forms.MessageBox]::Show($Message, "KubunDictate", "OK", "Error")
}

# A second click while it's already running should do nothing.
$createdNew = $false
$mutex = New-Object Threading.Mutex($true, "Local\KubunDictateLauncher", [ref]$createdNew)
if (-not $createdNew) { exit 0 }

function Get-TrayProcess {
    Get-CimInstance Win32_Process -Filter "Name='pythonw.exe'" |
        Where-Object { $_.CommandLine -like "*tray_client.py*" }
}

# A tray client started some other way (start_tray.bat, Run at startup):
# nothing for us to do, and starting a second one would fight over the hotkey.
if (Get-TrayProcess) { exit 0 }

foreach ($required in @($pythonw, $serverLauncher, $configPath)) {
    if (-not (Test-Path $required)) {
        Show-Error "Missing $required`n`nRun server\install.ps1 and client\windows\install.ps1 first."
        exit 1
    }
}

$port = "9505"
$portMatch = Select-String -Path $configPath -Pattern 'KUBUNDICTATE_PORT=(\d+)' | Select-Object -First 1
if ($portMatch) { $port = $portMatch.Matches[0].Groups[1].Value }
$healthUrl = "http://localhost:$port/health"

function Test-ServerUp {
    try {
        Invoke-WebRequest -Uri $healthUrl -TimeoutSec 2 -UseBasicParsing | Out-Null
        return $true
    } catch {
        return $false
    }
}

function Stop-Server {
    # By command line rather than by the PID we got at launch: switch_model.ps1
    # restarts the server, so the process we started may no longer be the one
    # holding the VRAM.
    Get-CimInstance Win32_Process -Filter "Name='python.exe'" |
        Where-Object { $_.CommandLine -like "*$serverDir*server.py*" } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

$startedServer = $false
try {
    if (-not (Test-ServerUp)) {
        $wrapper = Start-Process -FilePath $serverLauncher -WorkingDirectory $serverDir -WindowStyle Hidden -PassThru
        $startedServer = $true

        $deadline = (Get-Date).AddSeconds($readyTimeoutSec)
        while (-not (Test-ServerUp)) {
            if ($wrapper.HasExited) {
                Show-Error "The server stopped while starting.`n`nSee the end of:`n$serverLog"
                exit 1
            }
            if ((Get-Date) -gt $deadline) {
                Show-Error "The server wasn't ready after $($readyTimeoutSec / 60) minutes.`n`nSee the end of:`n$serverLog"
                exit 1
            }
            Start-Sleep -Milliseconds 500
        }
    }

    # Same working directory start_tray.bat uses (the client\ folder).
    $tray = Start-Process -FilePath $pythonw -ArgumentList "`"$trayScript`"" -WorkingDirectory $clientDir -PassThru
    $tray.WaitForExit()
} finally {
    if ($startedServer) { Stop-Server }
    $mutex.ReleaseMutex()
}
