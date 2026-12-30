# ============================================================
# LAUNCHER SCRIPT
# Runs build.ps1, then setup.ps1 (or setup-push.exe if present).
# Pauses at the end so the window stays open.
# Windows PowerShell 5.1+
# ============================================================

$ErrorActionPreference = "Stop"

function Write-Info { param([string]$M) Write-Host "[INFO] $M" -ForegroundColor Cyan }
function Write-Success { param([string]$M) Write-Host "[SUCCESS] $M" -ForegroundColor Green }
function Write-WarningMessage { param([string]$M) Write-Host "[WARNING] $M" -ForegroundColor Yellow }
function Write-ErrorLine { param([string]$M) Write-Host "[ERROR] $M" -ForegroundColor Red }

# --- Resolve script directory robustly ---
$scriptDir = $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($scriptDir)) {
    try {
        if ($MyInvocation.MyCommand.Path) {
            $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
        }
    } catch { }
}
if ([string]::IsNullOrWhiteSpace($scriptDir)) {
    $scriptDir = (Get-Location).Path
}

$buildScript = Join-Path $scriptDir "build.ps1"
$setupPs1    = Join-Path $scriptDir "setup.ps1"
$setupExe    = Join-Path $scriptDir "setup-push.exe"

Write-Host ""
Write-Host "============================================" -ForegroundColor Cyan
Write-Host "                 LAUNCHER" -ForegroundColor Cyan
Write-Host "============================================" -ForegroundColor Cyan
Write-Host ""
Write-Info "Script folder: $scriptDir"

# ------------------------------------------------------------
# 1. Pre-flight checks
# ------------------------------------------------------------

if (-not (Test-Path $buildScript)) {
    Write-ErrorLine "build.ps1 not found at: $buildScript"
    Read-Host "Press Enter to close" | Out-Null
    exit 1
}

Write-Success "Found build.ps1 : $buildScript"

$runnerPath = $null
$runnerKind = $null
if (Test-Path $setupExe) {
    $runnerPath = $setupExe
    $runnerKind = "exe"
    Write-Success "Found setup-push.exe : $setupExe"
}
elseif (Test-Path $setupPs1) {
    $runnerPath = $setupPs1
    $runnerKind = "ps1"
    Write-Success "Found setup.ps1 : $setupPs1"
}
else {
    Write-ErrorLine "Neither setup-push.exe nor setup.ps1 found in: $scriptDir"
    Read-Host "Press Enter to close" | Out-Null
    exit 1
}

# ------------------------------------------------------------
# 2. Run build.ps1
# ------------------------------------------------------------

Write-Host ""
Write-Info "Running build.ps1 ..."

& $buildScript
$buildExit = $LASTEXITCODE

if ($buildExit -ne 0) {
    Write-ErrorLine "build.ps1 failed (exit $buildExit). Aborting."
    Read-Host "Press Enter to close" | Out-Null
    exit $buildExit
}

Write-Success "build.ps1 completed (exit 0)."

# ------------------------------------------------------------
# 3. Run the setup runner (exe preferred, ps1 fallback)
# ------------------------------------------------------------

Write-Host ""
if ($runnerKind -eq "exe") {
    Write-Info "Running setup-push.exe ..."
    & $runnerPath
}
else {
    Write-Info "Running setup.ps1 ..."
    & $runnerPath
}

$setupExit = $LASTEXITCODE

if ($setupExit -ne 0) {
    Write-ErrorLine "Setup runner failed (exit $setupExit)."
    Read-Host "Press Enter to close" | Out-Null
    exit $setupExit
}

Write-Success "Setup completed (exit 0)."

# ------------------------------------------------------------
# 4. Done
# ------------------------------------------------------------

Write-Host ""
Write-Host "============================================" -ForegroundColor Green
Write-Host "             ALL DONE" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green

Read-Host "Press Enter to close" | Out-Null