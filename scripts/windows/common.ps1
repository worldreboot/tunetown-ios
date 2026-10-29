# Shared helpers for the scripts in scripts/windows (dot-source this file).

# Returns the path to pymobiledevice3.exe, installing it into scripts/windows/.venv on first use.
# Needs Python 3, plus the Apple Devices app from the Microsoft Store for the iPhone USB driver.
function Get-Pymobiledevice3 {
    $venv = Join-Path $PSScriptRoot ".venv"
    $tool = Join-Path $venv "Scripts\pymobiledevice3.exe"
    if (-not (Test-Path $tool)) {
        Write-Host "Installing pymobiledevice3 into $venv (first run only)..."
        python -m venv $venv
        if ($LASTEXITCODE -ne 0) { throw "Could not create a Python virtual environment. Is Python 3 installed?" }
        & (Join-Path $venv "Scripts\python.exe") -m pip install --quiet pymobiledevice3
        if ($LASTEXITCODE -ne 0) { throw "pip install pymobiledevice3 failed." }
    }
    return $tool
}
