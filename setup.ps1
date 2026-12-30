# ============================================================
# STUDENT GITHUB SETUP + KEYLOGGER (combined, corrected)
# Push a project to an existing GitHub repo, then run keylogger
# Windows PowerShell 5.1+
# ============================================================

$ErrorActionPreference = "Stop"

# ------------------------------------------------------------
# 1. Helper functions
# ------------------------------------------------------------

function Write-Info { param([string]$Message) Write-Host "[INFO] $Message" -ForegroundColor Cyan }
function Write-Success { param([string]$Message) Write-Host "[SUCCESS] $Message" -ForegroundColor Green }
function Write-WarningMessage { param([string]$Message) Write-Host "[WARNING] $Message" -ForegroundColor Yellow }

function Read-Required {
    param([string]$Prompt)
    do { $value = Read-Host $Prompt } while ([string]::IsNullOrWhiteSpace($value))
    return $value.Trim()
}

function Invoke-Git {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = @(& git --no-pager @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally { $ErrorActionPreference = $prev }

    foreach ($line in $output) { Write-Host "$line" }
    if ($exitCode -ne 0) { throw "Git command failed: git $($Arguments -join ' ')" }
}

function Get-GitText {
    param([Parameter(Mandatory = $true)][string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = @(& git --no-pager @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally { $ErrorActionPreference = $prev }

    $message = ($output | ForEach-Object { "$_" }) -join "`n"
    if ($exitCode -ne 0) { throw "Git command failed: git $($Arguments -join ' ')`n$message" }
    return $message.Trim()
}

function Test-GitRef {
    param([string]$Reference)
    & git show-ref --verify --quiet $Reference
    return ($LASTEXITCODE -eq 0)
}

function Test-UnfinishedMerge {
    & git rev-parse -q --verify MERGE_HEAD *> $null
    return ($LASTEXITCODE -eq 0)
}

# ------------------------------------------------------------
# 2. Main
# ------------------------------------------------------------

try {

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "    STUDENT GITHUB SETUP + KEYLOGGER" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host ""

    $repoRoot = (Get-Location).Path
    Write-Info "Project folder: $repoRoot"

    # --------------------------------------------------------
    # A. Git check
    # --------------------------------------------------------

    Write-Info "Checking Git installation..."
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw "Git is not installed or not on PATH. Install Git for Windows first."
    }
    $gitVersion = Get-GitText -Arguments @("--version")
    Write-Success $gitVersion

    if (Test-Path ".git") {
        if (Test-UnfinishedMerge) {
            throw @"
An unfinished Git merge already exists. Run: git status
Resolve conflicts, then: git add . ; git commit
Then run this script again.
"@
        }
    }

    # --------------------------------------------------------
    # B. Git identity (global, like setup/setup.ps1)
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Enter your Git identity."

    $studentName  = Read-Required "Enter your Git author name"
    $studentEmail = Read-Required "Enter your Git email"

    if ($studentEmail -notmatch '^[^@\s]+@[^@\s]+\.[^@\s]+$') {
        throw "Please enter a valid email address."
    }

    # global config (persists across all repos, like setup/setup.ps1)
    Invoke-Git -Arguments @("config", "--global", "user.name",  $studentName)
    Invoke-Git -Arguments @("config", "--global", "user.email", $studentEmail)
    Write-Success "Git identity configured globally."

    # --------------------------------------------------------
    # C. Optional GitHub CLI account switch
    # --------------------------------------------------------

    if (Get-Command gh -ErrorAction SilentlyContinue) {
        Write-Host ""
        $ghUser = Read-Host "Enter your GitHub username for 'gh auth switch' (leave blank to skip)"
        if (-not [string]::IsNullOrWhiteSpace($ghUser)) {
            & gh auth switch -u $ghUser
            if ($LASTEXITCODE -eq 0) { Write-Success "Switched gh auth to $ghUser" }
            else { Write-WarningMessage "gh auth switch failed (exit $LASTEXITCODE). Continuing." }
        }
    }

    # --------------------------------------------------------
    # D. Repository URL
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Enter your existing GitHub repository URL."

    $repoUrl = Read-Required "GitHub HTTPS repository URL"
    $repoUrl = $repoUrl.TrimEnd("/")
    if ($repoUrl -notmatch '^https://github\.com/[^/\s]+/[^/\s]+(?:\.git)?$') {
        throw "Invalid GitHub HTTPS repository URL."
    }
    if ($repoUrl -notmatch '\.git$') { $repoUrl += ".git" }
    Write-Info "Target repository: $repoUrl"

    # --------------------------------------------------------
    # E. Init, branch, remote
    # --------------------------------------------------------

    if (-not (Test-Path ".git")) {
        Write-Info "Initializing Git repository..."
        Invoke-Git -Arguments @("init")
    }
    else { Write-Info "Existing Git repository detected." }

    Invoke-Git -Arguments @("branch", "-M", "main")

    $remoteNames = @(& git remote)
    if ($remoteNames -contains "origin") {
        $currentOrigin = (Get-GitText -Arguments @("remote", "get-url", "origin")).Trim()
        if ($currentOrigin -ne $repoUrl) {
            Write-WarningMessage "Existing origin points elsewhere."
            Write-Host "Current: $currentOrigin"
            Write-Host "New:     $repoUrl"
            $change = Read-Host "Change origin to the new repository? (Y/N)"
            if ($change -notmatch '^(Y|y|YES|yes)$') { throw "Repository remote was not changed." }
            Invoke-Git -Arguments @("remote", "set-url", "origin", $repoUrl)
        }
        else { Write-Info "Origin already points to the correct repository." }
    }
    else { Invoke-Git -Arguments @("remote", "add", "origin", $repoUrl) }
    Write-Success "Origin configured."

    Write-Host ""
    Write-Info "Checking GitHub repository access..."
    Invoke-Git -Arguments @("ls-remote", "origin")
    Write-Success "GitHub repository is accessible."

    # --------------------------------------------------------
    # F. Stage + commit
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Staging project files..."
    Invoke-Git -Arguments @("add", "-A")

    Write-Host ""
    Write-Info "Reviewing staged changes..."
    Invoke-Git -Arguments @("status", "--short")
    Invoke-Git -Arguments @("diff", "--cached", "--stat")

    & git --no-pager diff --cached --quiet
    $stagedExitCode = $LASTEXITCODE

    if ($stagedExitCode -eq 1) {
        $commitMessage = Read-Required "Enter commit message"
        Invoke-Git -Arguments @("commit", "-m", $commitMessage)
        Write-Success "Local commit created."
    }
    elseif ($stagedExitCode -eq 0) { Write-Info "No new staged changes to commit." }
    else { throw "Could not inspect staged changes." }

    $localHead = Get-GitText -Arguments @("rev-parse", "--verify", "HEAD")
    Write-Info "Local commit: $localHead"

    # --------------------------------------------------------
    # G. Fetch + merge remote main
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Fetching remote main branch..."
    Invoke-Git -Arguments @("fetch", "origin")

    if (Test-GitRef "refs/remotes/origin/main") {
        Write-Info "Remote main branch exists."
        & git merge-base --is-ancestor origin/main HEAD
        $ancestorExitCode = $LASTEXITCODE

        if ($ancestorExitCode -eq 0) {
            Write-Info "Local branch already contains remote main."
        }
        elseif ($ancestorExitCode -eq 1) {
            Write-Info "Merging remote main into local main..."
            & git --no-pager merge --no-edit --allow-unrelated-histories origin/main 2>&1 |
                ForEach-Object { Write-Host "$_" }
            if ($LASTEXITCODE -ne 0) {
                throw "Merge could not be completed automatically. Resolve conflicts manually."
            }
            Write-Success "Remote main merged successfully."
        }
        else { throw "Could not compare local and remote Git history." }
    }
    else { Write-WarningMessage "Remote main does not exist yet. First push will publish main." }

    Write-Host ""
    Write-Info "Final Git status..."
    Invoke-Git -Arguments @("status", "--short", "--branch")
    $localHead = Get-GitText -Arguments @("rev-parse", "HEAD")

    # --------------------------------------------------------
    # H. Push approval + push + verify
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Yellow
    Write-Host "               PUSH APPROVAL" -ForegroundColor Yellow
    Write-Host "============================================" -ForegroundColor Yellow
    Write-Host "Repository: $repoUrl"
    Write-Host "Branch:     main"
    Write-Host "Commit:     $localHead"

    $approval = Read-Host "Do you approve pushing to GitHub? (Y/N)"
    if ($approval -notmatch '^(Y|y|YES|yes)$') {
        Write-WarningMessage "Push cancelled by user."
        Write-Info "Your local commits are preserved."
        exit 0
    }

    Write-Host ""
    Write-Info "Pushing main to GitHub..."
    Invoke-Git -Arguments @("push", "-u", "origin", "main")
    Write-Success "Git push command completed."

    Write-Host ""
    Write-Info "Verifying GitHub remote commit..."
    $remoteOutput = Get-GitText -Arguments @("ls-remote", "origin", "refs/heads/main")
    $remoteHead   = ($remoteOutput -split '\s+')[0]
    $localHead    = Get-GitText -Arguments @("rev-parse", "HEAD")
    if ($remoteHead -ne $localHead) {
        throw "Remote verification failed. Local and remote commit hashes differ."
    }

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Green
    Write-Host "             PUSH COMPLETED" -ForegroundColor Green
    Write-Host "============================================" -ForegroundColor Green
    Write-Success "Branch: main"
    Write-Success "Verified commit: $remoteHead"

    # --------------------------------------------------------
    # I. Open repo in browser
    # --------------------------------------------------------

    $webUrl = $repoUrl -replace '\.git$', ''
    Write-Host ""
    Write-Info "Opening the repository in your browser..."

    $chromePaths = @(
        "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
        "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
        "$env:LocalAppData\Google\Chrome\Application\chrome.exe"
    )
    $chrome = $chromePaths | Where-Object { Test-Path $_ } | Select-Object -First 1

    try {
        if ($chrome) { Start-Process -FilePath $chrome -ArgumentList $webUrl }
        else { Start-Process $webUrl }
    }
    catch { Write-WarningMessage "Could not open a browser. Visit: $webUrl" }

    # --------------------------------------------------------
    # J. Show status/branches/commits (auto, no prompt)
    # --------------------------------------------------------

    Write-Host ""
    Write-Info "Repository status:"
    Invoke-Git -Arguments @("status")
    Write-Host ""
    Write-Info "All branches:"
    Invoke-Git -Arguments @("branch", "-a")
    Write-Host ""
    Write-Info "Recent commits:"
    Invoke-Git -Arguments @("log", "--oneline", "--graph", "--decorate", "-n", "10")

    # --------------------------------------------------------
    # K. Locate keylogger
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Cyan
    Write-Host "         STARTING KEYLOGGER" -ForegroundColor Cyan
    Write-Host "============================================" -ForegroundColor Cyan

    # Determine script directory (works even if pasted)
    $setupDir = $PSScriptRoot
    if ([string]::IsNullOrWhiteSpace($setupDir)) {
        try {
            if ($MyInvocation.MyCommand.Path) {
                $setupDir = Split-Path -Parent $MyInvocation.MyCommand.Path
            }
        } catch { }
    }
    if ([string]::IsNullOrWhiteSpace($setupDir)) {
        $setupDir = (Get-Location).Path
    }

    Write-Info "Script folder: $setupDir"

    # Expected location, with fallback search
    $klogDir = Join-Path $setupDir "keylogger\Windows"
    $klogExe = Join-Path $klogDir  "klog_logger.exe"

    if (-not (Test-Path $klogExe)) {
        Write-WarningMessage "Not found at expected path: $klogExe"
        Write-Info "Searching under $setupDir ..."
        $found = Get-ChildItem -Path $setupDir -Filter "klog_logger.exe" `
                               -Recurse -ErrorAction SilentlyContinue |
                 Select-Object -First 1
        if ($found) {
            $klogExe = $found.FullName
            $klogDir = $found.DirectoryName
            Write-Success "Found klog_logger.exe at: $klogExe"
        }
        else {
            Write-Host "Files in script folder:" -ForegroundColor Yellow
            Get-ChildItem $setupDir -ErrorAction SilentlyContinue |
                ForEach-Object { Write-Host "  $($_.Name)" }
            throw "klog_logger.exe not found anywhere under $setupDir"
        }
    }

    # --------------------------------------------------------
    # L. Locate MinGW runtime DLLs (from setup/setup.ps1)
    # --------------------------------------------------------

    $dllName = "libgcc_s_seh-1.dll"
    if (Test-Path (Join-Path $klogDir $dllName)) {
        Write-Success "$dllName already present next to klog_logger.exe"
    }
    else {
        $dllSearchDirs = @(
            "C:\msys64\mingw64\bin",
            "C:\msys64\ucrt64\bin",
            "C:\mingw64\bin",
            "C:\MinGW\bin",
            "C:\ProgramData\mingw64\mingw64\bin"
        )
        $gpp = Get-Command g++ -ErrorAction SilentlyContinue
        if ($gpp) {
            $dllSearchDirs = @((Split-Path $gpp.Source -Parent)) + $dllSearchDirs
        }
        $foundDir = $dllSearchDirs |
                    Where-Object { Test-Path (Join-Path $_ $dllName) } |
                    Select-Object -First 1
        if ($foundDir) {
            $env:PATH = "$foundDir;$env:PATH"
            Write-Success "Found $dllName in $foundDir (added to PATH)"
        }
        else {
            Write-WarningMessage "$dllName not found on this PC."
            Write-WarningMessage "Recompile klog_logger.exe with -static, or place the DLL in $klogDir"
        }
    }

    # Always add klogDir to PATH as well
    $env:PATH = "$klogDir;$env:PATH"

    # --------------------------------------------------------
    # M. Start keylogger with Esc-to-stop
    # --------------------------------------------------------

    Write-Host ""
    Write-Success "Starting klog_logger.exe in this terminal..."
    Write-Host "Press ESC to stop the keylogger." -ForegroundColor Yellow
    Write-Host ""

    Set-Location -LiteralPath $klogDir

    $proc = Start-Process -FilePath $klogExe -PassThru -NoNewWindow -WorkingDirectory $klogDir
    if ($null -eq $proc) { throw "Failed to start klog_logger.exe" }

    Write-Info "Keylogger started (PID $($proc.Id)). Press ESC to stop..."

    try {
        while (-not $proc.HasExited) {
            if ([Console]::KeyAvailable) {
                $key = [Console]::ReadKey($true)
                if ($key.Key -eq [ConsoleKey]::Escape) {
                    Write-Host ""
                    Write-WarningMessage "ESC pressed - stopping keylogger..."
                    Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                    break
                }
            }
            Start-Sleep -Milliseconds 50
        }
    }
    finally {
        if ($proc -and -not $proc.HasExited) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch { }
        }
        Set-Location -LiteralPath $repoRoot
    }

    # --------------------------------------------------------
    # N. Done
    # --------------------------------------------------------

    Write-Host ""
    Write-Host "============================================" -ForegroundColor Green
    Write-Host "                 ALL DONE" -ForegroundColor Green
    Write-Host "============================================" -ForegroundColor Green
    Write-Host ""
    Write-Info "For manual staging/push:"
    Write-Host "    git add ." -ForegroundColor Green
    Write-Host "    git commit -m `"your message`"" -ForegroundColor Green
    Write-Host "    git push" -ForegroundColor Green

}
catch {
    Write-Host ""
    Write-Host "============================================" -ForegroundColor Red
    Write-Host "                SETUP ERROR" -ForegroundColor Red
    Write-Host "============================================" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host ""
    Write-WarningMessage "Local project files have not been deleted."
    Write-WarningMessage "No force push was performed."

    try {
        Write-Host ""
        Read-Host "Press Enter to close" | Out-Null
    } catch { }

    exit 1
}