<#
.SYNOPSIS
Streams TuneTown's logs live from an iPhone connected to this Windows PC over USB.

.DESCRIPTION
Shows the app's print() output (routed to the unified log by TuneTown/App/AppDiagnostics.swift)
and the rhythm game's [RhythmPerf] timing lines. Works with Debug, development-installed and
TestFlight builds; App Store builds show <private> instead of message text.

Needs Python 3 and the Apple Devices app from the Microsoft Store (it installs the iPhone USB driver).
The first run installs pymobiledevice3 into scripts/windows/.venv.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\device-logs.ps1

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\device-logs.ps1 -Match RhythmPerf -OutFile rhythm.log
#>
param(
    # Only show lines containing this text, e.g. RhythmPerf or ContentView
    [string]$Match,
    # Also save every line to this file
    [string]$OutFile,
    [string]$ProcessName = "TuneTown"
)

$ErrorActionPreference = "Stop"
. (Join-Path $PSScriptRoot "common.ps1")
$tool = Get-Pymobiledevice3

$toolArgs = @("syslog", "live", "--process-name", $ProcessName, "--label")
if ($Match) { $toolArgs += @("--match", $Match) }
if ($OutFile) { $toolArgs += @("--out", $OutFile) }

Write-Host "Streaming $ProcessName logs. Unlock the iPhone and tap Trust if asked. Ctrl+C to stop."
& $tool @toolArgs
