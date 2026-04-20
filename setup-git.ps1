[CmdletBinding()]
param(
    [string]$MainBranch = "main",
    [string]$RemoteUrl,
    [switch]$CreateGitIgnore,
    [switch]$MakeInitialCommit,
    [string]$InitialCommitMessage = "chore: initial commit",
    [switch]$PushToOrigin,
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Assert-GitInstalled {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw "Git was not found in PATH. Install Git first: https://git-scm.com/downloads"
    }
}

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Args,
        [switch]$AllowFailure
    )

    & git @Args
    $exitCode = $LASTEXITCODE
    if (-not $AllowFailure -and $exitCode -ne 0) {
        throw "git $($Args -join ' ') failed with exit code $exitCode"
    }

    return $exitCode
}

function New-CommonGitIgnore {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    $content = @"
# OS
.DS_Store
Thumbs.db

# Environment files
.env
.env.*

# Logs
*.log

# Editors
.vscode/
.idea/

# Node
node_modules/
dist/
build/
coverage/

# Python
__pycache__/
*.py[cod]
.venv/
venv/
.pytest_cache/

# .NET
bin/
obj/

# Archives
*.zip
*.tar
*.gz
"@

    Set-Content -Path $Path -Value $content -Encoding UTF8
}

Assert-GitInstalled

$repoPath = Join-Path -Path (Get-Location) -ChildPath ".git"
$repoExists = Test-Path -Path $repoPath

if (-not $repoExists) {
    $initExitCode = Invoke-Git -Args @("init", "-b", $MainBranch) -AllowFailure
    if ($initExitCode -ne 0) {
        Invoke-Git -Args @("init")
        Invoke-Git -Args @("branch", "-M", $MainBranch)
    }
    Write-Host "Initialized Git repository with branch '$MainBranch'."
} elseif ($Force) {
    Invoke-Git -Args @("branch", "-M", $MainBranch)
    Write-Host "Repository already existed. Renamed current branch to '$MainBranch'."
} else {
    Write-Host "Git repository already exists. Skipping init."
}

$gitIgnorePath = Join-Path -Path (Get-Location) -ChildPath ".gitignore"
if ($CreateGitIgnore -and -not (Test-Path -Path $gitIgnorePath)) {
    New-CommonGitIgnore -Path $gitIgnorePath
    Write-Host "Created .gitignore with common defaults."
} elseif ($CreateGitIgnore) {
    Write-Host ".gitignore already exists. Skipping creation."
}

if ($RemoteUrl) {
    & git remote get-url origin *> $null
    $originExists = ($LASTEXITCODE -eq 0)

    if ($originExists) {
        if ($Force) {
            Invoke-Git -Args @("remote", "set-url", "origin", $RemoteUrl)
            Write-Host "Updated origin remote."
        } else {
            Write-Host "Origin remote already exists. Use -Force to overwrite it."
        }
    } else {
        Invoke-Git -Args @("remote", "add", "origin", $RemoteUrl)
        Write-Host "Added origin remote."
    }
}

if ($MakeInitialCommit) {
    $userName = (& git config --get user.name)
    $userEmail = (& git config --get user.email)

    if ([string]::IsNullOrWhiteSpace($userName) -or [string]::IsNullOrWhiteSpace($userEmail)) {
        throw "Git user.name or user.email is not configured for this repo. Configure them before committing."
    }

    Invoke-Git -Args @("add", ".")

    $hasChanges = $false
    & git diff --cached --quiet
    if ($LASTEXITCODE -ne 0) {
        $hasChanges = $true
    }

    if ($hasChanges) {
        Invoke-Git -Args @("commit", "-m", $InitialCommitMessage)
        Write-Host "Created initial commit."
    } else {
        Write-Host "Nothing to commit."
    }
}

if ($PushToOrigin) {
    & git remote get-url origin *> $null
    $originExistsForPush = ($LASTEXITCODE -eq 0)

    if (-not $originExistsForPush) {
        throw "No 'origin' remote is configured. Provide -RemoteUrl or add origin before using -PushToOrigin."
    }

    Invoke-Git -Args @("push", "-u", "origin", $MainBranch)
    Write-Host "Pushed '$MainBranch' to origin."
}

if (-not $RemoteUrl -and -not $PushToOrigin) {
    Write-Host "No remote URL was provided. To connect GitHub, pass -RemoteUrl, then run with -PushToOrigin."
}

Write-Host "\nDone."
Invoke-Git -Args @("status", "--short", "--branch")
