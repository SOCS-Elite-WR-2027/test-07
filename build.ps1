# ============================================================
# BUILD SCRIPT
# Verifies toolchain and runs the project's build step.
# Windows PowerShell 5.1+
# ============================================================

$ErrorActionPreference = "Stop"

# ------------------------------------------------------------
# 1. Helper functions
# ------------------------------------------------------------

function Write-Info {
    param([string]$Message)
    Write-Host "[INFO] $Message" -ForegroundColor Cyan
}

function Write-Success {
    param([string]$Message)
    Write-Host "[SUCCESS] $Message" -ForegroundColor Green
}

function Write-WarningMessage {
    param([string]$Message)
    Write-Host "[WARNING] $Message" -ForegroundColor Yellow
}

function Write-ErrorLine {
    param([string]$Message)
    Write-Host "[ERROR] $Message" -ForegroundColor Red
}

function Invoke-Step {
    param(
        [string]$Name,
        [scriptblock]$Action
    )
    Write-Info "Running: $Name"
    try {
        & $Action
        Write-Success "$Name completed."
    }
    catch {
        Write-ErrorLine "$Name failed: $($_.Exception.Message)"
        throw
    }
}

# ------------------------------------------------------------
# 2. Main
# ------------------------------------------------------------

try {

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "                BUILD SCRIPT" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host ""

    # Always use the script's own folder as the project root
    $projectRoot = $PSScriptRoot
    if ([string]::IsNullOrWhiteSpace($projectRoot)) {
        try {
            if ($MyInvocation.MyCommand.Path) {
                $projectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
            }
        } catch { }
    }
    if ([string]::IsNullOrWhiteSpace($projectRoot)) {
        $projectRoot = (Get-Location).Path
    }

    Write-Info "Project folder: $projectRoot"

    if (-not (Test-Path $projectRoot)) {
        throw "Project folder does not exist: $projectRoot"
    }

    # --------------------------------------------------------
    # 1. Detect project type
    # --------------------------------------------------------

    $hasPackageJson = Test-Path (Join-Path $projectRoot "package.json")
    $hasDotnetProj  = (Get-ChildItem -Path $projectRoot -Filter "*.csproj" -ErrorAction SilentlyContinue | Select-Object -First 1) -ne $null
    $hasPyProject   = (Test-Path (Join-Path $projectRoot "requirements.txt")) -or (Test-Path (Join-Path $projectRoot "pyproject.toml"))
    $hasMakefile    = Test-Path (Join-Path $projectRoot "Makefile")

    Write-Info "Detected project types:"
    Write-Host "  package.json : $hasPackageJson"
    Write-Host "  .csproj      : $hasDotnetProj"
    Write-Host "  python       : $hasPyProject"
    Write-Host "  Makefile     : $hasMakefile"

    if (-not ($hasPackageJson -or $hasDotnetProj -or $hasPyProject -or $hasMakefile)) {
        Write-WarningMessage "No known build system detected. Nothing to build."
        Write-Success "Build step skipped (no-op)."
        exit 0
    }

    # --------------------------------------------------------
    # 2. Run the appropriate build
    # --------------------------------------------------------

    if ($hasPackageJson) {
        if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
            throw "package.json found but npm is not on PATH."
        }
        $npmVersion = (& npm --version 2>&1 | Out-String).Trim()
        Write-Success "npm $npmVersion"

        if (-not (Test-Path (Join-Path $projectRoot "node_modules"))) {
            Invoke-Step "npm install" { & npm install --prefix $projectRoot | Out-Host }
        }
        else {
            Write-Info "node_modules already present, skipping npm install."
        }

        $pkg = Get-Content (Join-Path $projectRoot "package.json") -Raw | ConvertFrom-Json
        if ($pkg.scripts -and $pkg.scripts.PSObject.Properties.Name -contains "build") {
            Invoke-Step "npm run build" { & npm run build --prefix $projectRoot | Out-Host }
        }
        else {
            Write-WarningMessage "No 'build' script in package.json. Skipping npm run build."
        }
    }

    if ($hasDotnetProj) {
        if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
            throw ".csproj found but dotnet is not on PATH."
        }
        $dotnetVersion = (& dotnet --version 2>&1 | Out-String).Trim()
        Write-Success "dotnet $dotnetVersion"

        $csproj = Get-ChildItem -Path $projectRoot -Filter "*.csproj" -ErrorAction SilentlyContinue | Select-Object -First 1
        Invoke-Step "dotnet build $($csproj.Name)" {
            & dotnet build $csproj.FullName --configuration Release | Out-Host
        }
    }

    if ($hasPyProject) {
        if (-not (Get-Command python -ErrorAction SilentlyContinue)) {
            throw "Python project detected but python is not on PATH."
        }
        $pyVersion = (& python --version 2>&1 | Out-String).Trim()
        Write-Success $pyVersion

        if (Test-Path (Join-Path $projectRoot "requirements.txt")) {
            Invoke-Step "pip install -r requirements.txt" {
                & python -m pip install -r (Join-Path $projectRoot "requirements.txt") | Out-Host
            }
        }
        else {
            Write-Info "No requirements.txt; assuming dependencies are managed elsewhere."
        }
    }

    if ($hasMakefile) {
        if (-not (Get-Command make -ErrorAction SilentlyContinue)) {
            Write-WarningMessage "Makefile found but 'make' is not on PATH. Skipping."
        }
        else {
            Invoke-Step "make" { & make -C $projectRoot | Out-Host }
        }
    }

    # --------------------------------------------------------
    # 3. Summary
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Green
    Write-Host "             BUILD COMPLETED" -ForegroundColor Green
    Write-Host "============================================" -ForegroundColor Green
    Write-Success "All build steps finished successfully."
}
catch {
    Write-Host ""
    Write-Host "============================================" -ForegroundColor Red
    Write-Host "              BUILD FAILED" -ForegroundColor Red
    Write-Host "============================================" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}