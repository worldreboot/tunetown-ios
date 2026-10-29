<#
.SYNOPSIS
Builds TuneTown on Codemagic and installs it on the iPhone connected to this PC over USB.

.DESCRIPTION
Starts the ios-dev-device workflow (codemagic.yaml) for a branch, waits for it, downloads the
development-signed IPA and installs it with pymobiledevice3. The branch must be pushed to GitHub,
since Codemagic builds from there.

Needs the CODEMAGIC_API_TOKEN and CODEMAGIC_APP_ID environment variables, an iPhone with
Developer Mode on that is registered for development (see docs/release-build/CODEMAGIC_SETUP.md),
and the Apple Devices app from the Microsoft Store.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\install-build.ps1
Builds the current branch (Debug) and installs it.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\install-build.ps1 -Release
Optimized build: use it to judge rhythm-game timing, since Debug builds run slower.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\install-build.ps1 -Latest
Installs the newest finished dev build of the branch without starting a new one.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\install-build.ps1 -Ipa C:\Downloads\TuneTown.ipa
Installs an IPA you already have.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File scripts\windows\install-build.ps1 -DeviceId
Prints the connected iPhone's UDID (for the IOS_DEVICE_UDID variable in Codemagic).
#>
param(
    [string]$Ipa,
    [string]$Branch,
    [switch]$Release,
    [switch]$Latest,
    [switch]$DeviceId
)

$ErrorActionPreference = "Stop"
# Invoke-WebRequest downloads very slowly with the progress bar on in Windows PowerShell 5.1
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
. (Join-Path $PSScriptRoot "common.ps1")

$api = "https://api.codemagic.io"
$workflowId = "ios-dev-device"
$tool = Get-Pymobiledevice3

if ($DeviceId) {
    $udids = & $tool usbmux list --usb --simple | Out-String | ConvertFrom-Json
    if (-not $udids) { throw "No iPhone found over USB. Plug it in, unlock it and tap Trust." }
    $udids | ForEach-Object { Write-Host "UDID: $_" }
    return
}

function Invoke-Codemagic([string]$Method, [string]$Path, $Body) {
    $request = @{
        Method          = $Method
        Uri             = "$api$Path"
        Headers         = @{ "x-auth-token" = $env:CODEMAGIC_API_TOKEN }
        ContentType     = "application/json"
        UseBasicParsing = $true
    }
    if ($Body) { $request.Body = $Body | ConvertTo-Json -Depth 5 }
    Invoke-RestMethod @request
}

if (-not $Ipa) {
    if (-not $env:CODEMAGIC_API_TOKEN -or -not $env:CODEMAGIC_APP_ID) {
        throw "Set CODEMAGIC_API_TOKEN and CODEMAGIC_APP_ID first (see docs/release-build/CODEMAGIC_SETUP.md)."
    }
    $appId = $env:CODEMAGIC_APP_ID

    if (-not $Branch) {
        $Branch = (git -C $PSScriptRoot rev-parse --abbrev-ref HEAD).Trim()
        # git writes to stderr when there's no upstream; don't let Stop turn that into an exception
        $ErrorActionPreference = "Continue"
        $unpushed = git -C $PSScriptRoot rev-list --count '@{u}..HEAD' 2>$null
        $ErrorActionPreference = "Stop"
        if ($LASTEXITCODE -ne 0) {
            Write-Warning "Branch '$Branch' isn't on GitHub yet. Push it first: git push -u origin $Branch"
        } elseif ([int]$unpushed -gt 0) {
            Write-Warning "$unpushed local commit(s) aren't pushed, so Codemagic won't build them. Run: git push"
        }
    }

    if ($Latest) {
        $builds = (Invoke-Codemagic GET "/builds?appId=$appId&workflowId=$workflowId&branch=$Branch").builds
        $build = $builds | Where-Object { $_.status -eq "finished" } | Select-Object -First 1
        if (-not $build) { throw "No finished $workflowId build found for branch '$Branch'." }
        Write-Host "Using build $($build._id)"
    } else {
        $body = @{ appId = $appId; workflowId = $workflowId; branch = $Branch }
        if ($Release) { $body.environment = @{ variables = @{ BUILD_CONFIG = "Release" } } }
        $buildId = (Invoke-Codemagic POST "/builds" $body).buildId
        $config = if ($Release) { "Release" } else { "Debug" }
        Write-Host "Started $config build of '$Branch': https://codemagic.io/app/$appId/build/$buildId"
        Write-Host "This usually takes 15-25 minutes."

        $doneStates = @("finished", "failed", "canceled", "timeout", "skipped")
        do {
            Start-Sleep -Seconds 30
            $build = (Invoke-Codemagic GET "/builds/$buildId").build
            Write-Host "  $(Get-Date -Format HH:mm:ss)  $($build.status)"
        } while ($build.status -notin $doneStates)

        if ($build.status -ne "finished") {
            throw "Build $($build.status). Logs: https://codemagic.io/app/$appId/build/$buildId"
        }
    }

    $artefact = $build.artefacts | Where-Object { $_.name -like "*.ipa" } | Select-Object -First 1
    if (-not $artefact) { throw "The build has no .ipa artifact." }
    $Ipa = Join-Path $env:TEMP "TuneTown-$($build._id).ipa"
    Write-Host "Downloading $($artefact.name)..."
    Invoke-WebRequest -Uri $artefact.url -Headers @{ "x-auth-token" = $env:CODEMAGIC_API_TOKEN } -OutFile $Ipa -UseBasicParsing
}

if (-not (Test-Path $Ipa)) { throw "IPA not found: $Ipa" }

Write-Host "Installing $Ipa on the connected iPhone (keep it unlocked)..."
& $tool apps install $Ipa
if ($LASTEXITCODE -ne 0) {
    throw @"
Install failed. Check that:
  - the iPhone is plugged in, unlocked and trusts this PC
  - Developer Mode is on (Settings > Privacy & Security). If it's missing, run:
      $tool amfi reveal-developer-mode
  - the iPhone's UDID was registered before the build (IOS_DEVICE_UDID in Codemagic)
"@
}
Write-Host "Installed. Open TuneTown on the iPhone. For logs, run scripts\windows\device-logs.ps1"
