# AI Room GitHub bootstrap - Windows PowerShell 5.1 compatible.
# Idempotent: creates the repo if needed, adds origin if missing, and never force-pushes.
$ErrorActionPreference = 'Stop'
$RepoName = 'ai-room'
$Visibility = 'public'
$Description = 'Personal CCCC AI group chat workspace'
Set-Location $PSScriptRoot

# Run native executables with PowerShell's native-stderr-to-ErrorRecord behavior
# disabled temporarily. This prevents expected git/gh stderr from terminating
# Windows PowerShell 5.1 before LASTEXITCODE can be inspected.
function Invoke-Native {
    param(
        [Parameter(Mandatory=$true)][string]$Exe,
        [Parameter(Mandatory=$true)][string[]]$Arguments,
        [switch]$Capture
    )
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $raw = @(& $Exe @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousPreference
    }
    $lines = @($raw | ForEach-Object { $_.ToString() })
    $text = ($lines -join [Environment]::NewLine).Trim()
    if ($exitCode -ne 0) {
        $detail = if ($text) { $text } else { '(no diagnostic output)' }
        throw "$Exe failed (exit $exitCode): $detail"
    }
    if (!$Capture) {
        foreach ($line in $lines) { Write-Host $line }
    }
    return $text
}

function Run {
    param([string]$Exe, [string[]]$Arguments)
    [void](Invoke-Native -Exe $Exe -Arguments $Arguments)
}

function RunCapture {
    param([string]$Exe, [string[]]$Arguments)
    return (Invoke-Native -Exe $Exe -Arguments $Arguments -Capture)
}

function Invoke-NativeAllowFailure {
    param([string]$Exe, [string[]]$Arguments)
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $raw = @(& $Exe @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousPreference
    }
    $lines = @($raw | ForEach-Object { $_.ToString() })
    return [pscustomobject]@{
        ExitCode = [int]$exitCode
        Output = (($lines -join [Environment]::NewLine).Trim())
    }
}

function Invoke-GhApiAllowFailure {
    param([string[]]$Arguments)
    return (Invoke-NativeAllowFailure -Exe 'gh' -Arguments $Arguments)
}

try {
    foreach ($exe in @('git','gh','python','node')) {
        if (!(Get-Command $exe -ErrorAction SilentlyContinue)) {
            throw "Install $exe and restart this script."
        }
    }

    Write-Host '[CHECK] GitHub login'
    $auth = Invoke-GhApiAllowFailure @('auth','status')
    if ($auth.ExitCode -ne 0) {
        Write-Host $auth.Output
        Run 'gh' @('auth','login')
        $auth = Invoke-GhApiAllowFailure @('auth','status')
        if ($auth.ExitCode -ne 0) { throw "GitHub login failed: $($auth.Output)" }
    } else {
        Write-Host $auth.Output
    }

    $owner = (RunCapture 'gh' @('api','user','--jq','.login')).Trim()
    $repo = "$owner/$RepoName"
    $url = "https://github.com/$repo.git"
    $pages = "https://$owner.github.io/$RepoName/"

    Write-Host "[CHECK] Target: $repo ($Visibility)"
    Write-Host 'This will upload project source. No chats or credentials should be committed.'
    $confirmation = (Read-Host 'Continue? Type yes or y').Trim()
    if ($confirmation -notmatch '^(?i:y|yes)$') { throw 'Cancelled by user.' }

    Run 'node' @('--check','assets/app.js')
    Run 'python' @('-m','unittest','discover','-s','tests')

    $gitName = Invoke-NativeAllowFailure 'git' @('config','--get','user.name')
    $gitEmail = Invoke-NativeAllowFailure 'git' @('config','--get','user.email')
    if ($gitName.ExitCode -ne 0 -or !$gitName.Output) {
        throw 'Git user.name is missing. Run: git config --global user.name "Your Name"'
    }
    if ($gitEmail.ExitCode -ne 0 -or !$gitEmail.Output) {
        throw 'Git user.email is missing. Run: git config --global user.email "you@example.com"'
    }

    if (!(Test-Path '.git')) { Run 'git' @('init','-b','main') }
    $branch = (RunCapture 'git' @('branch','--show-current')).Trim()
    if ($branch -ne 'main') {
        throw "Current branch is '$branch', expected 'main'. No branch was renamed."
    }

    Write-Host "[CHECK] Looking up https://github.com/$repo using GitHub REST API"
    $repoCheck = Invoke-GhApiAllowFailure @('api',"repos/$repo")
    if ($repoCheck.ExitCode -eq 0) {
        Write-Host "[OK] Repository already exists: $repo"
    } elseif ($repoCheck.Output -match '(?i)(404|not found)') {
        Write-Host '[INFO] Repository not found. Creating it through GitHub REST API...'
        $createResult = Invoke-GhApiAllowFailure @('api','--method','POST','user/repos','-f',"name=$RepoName",'-F','private=false','-f',"description=$Description")
        if ($createResult.ExitCode -ne 0) {
            throw "Repository creation failed (exit $($createResult.ExitCode)): $($createResult.Output)"
        }
        Write-Host "[OK] Repository creation request succeeded."
        $created = $false
        for ($i = 0; $i -lt 15 -and !$created; $i++) {
            Start-Sleep -Seconds 2
            $verify = Invoke-GhApiAllowFailure @('api',"repos/$repo")
            if ($verify.ExitCode -eq 0) { $created = $true }
        }
        if (!$created) {
            throw "Repository creation was requested but $repo could not be read back. Last response: $($verify.Output)"
        }
        Write-Host "[OK] Repository created: $repo"
    } else {
        throw "Could not verify repository access (exit $($repoCheck.ExitCode)): $($repoCheck.Output)"
    }

    $repoJson = RunCapture 'gh' @('api',"repos/$repo")
    $repoInfo = $repoJson | ConvertFrom-Json
    $actualVisibility = if ([bool]$repoInfo.private) { 'private' } else { 'public' }
    if ($actualVisibility -ne $Visibility) {
        throw "Repository visibility is $actualVisibility, expected $Visibility. No files were pushed."
    }

    # Important: `git remote get-url origin` emits an error if origin is absent.
    # In Windows PowerShell 5.1 that stderr can terminate the script. Check the
    # harmless `git remote` list first, and only query get-url when origin exists.
    $remoteText = (RunCapture 'git' @('remote')).Trim()
    $remoteNames = @($remoteText -split '\r?\n' | Where-Object { $_ })
    if ($remoteNames -contains 'origin') {
        $remote = (RunCapture 'git' @('remote','get-url','origin')).Trim()
        $allowedRemotes = @($url,"https://github.com/$repo","git@github.com:$repo.git","ssh://git@github.com/$repo.git")
        if ($remote -notin $allowedRemotes) {
            throw "Existing origin '$remote' does not match '$url'. No remote changed."
        }
        Write-Host "[OK] Existing origin: $remote"
    } else {
        Run 'git' @('remote','add','origin',$url)
        Write-Host "[OK] Added origin: $url"
    }

    # Explicit allowlist: do not stage arbitrary files from the user's folder.
    Run 'git' @('add','--','index.html','404.html','site.webmanifest','robots.txt','assets','.github','bridge.py','prepare_pages.py','tests','README.md','LICENSE','.gitignore','.gitattributes','github-bootstrap.cmd','github-bootstrap.ps1','start-bridge.cmd')
    $stagedText = RunCapture 'git' @('diff','--cached','--name-only')
    $staged = @($stagedText -split '\r?\n' | Where-Object { $_ })
    if ($staged | Where-Object { $_ -match '(^|/)(\.bridge-token|\.env(\..*)?|\.cccc)(/|$)' }) {
        throw 'Sensitive files are staged. Remove them before continuing.'
    }

    $diff = Invoke-NativeAllowFailure 'git' @('diff','--cached','--quiet')
    if ($diff.ExitCode -eq 1) {
        Run 'git' @('commit','-m','feat: add AI Room workspace and Pages deployment')
    } elseif ($diff.ExitCode -ne 0) {
        throw "git diff failed: $($diff.Output)"
    } else {
        Write-Host '[INFO] No new staged changes to commit.'
    }

    Run 'gh' @('auth','setup-git')
    Run 'git' @('push','-u','origin','main')
    Write-Host '[OK] Source pushed. Configuring Pages.'

    $pagesCheck = Invoke-GhApiAllowFailure @('api',"repos/$repo/pages")
    if ($pagesCheck.ExitCode -ne 0) {
        if ($pagesCheck.Output -match '(?i)(404|not found)') {
            Run 'gh' @('api','--method','POST',"repos/$repo/pages",'-f','build_type=workflow')
        } else {
            throw "Could not read GitHub Pages settings (exit $($pagesCheck.ExitCode)): $($pagesCheck.Output)"
        }
    } else {
        Run 'gh' @('api','--method','PUT',"repos/$repo/pages",'-f','build_type=workflow')
    }

    Run 'gh' @('api','--method','PATCH',"repos/$repo",'-f',"description=$Description",'-f',"homepage=$pages")
    Run 'gh' @('api','--method','PUT',"repos/$repo/topics",'-f','names[]=ai-agents','-f','names[]=cccc','-f','names[]=github-pages')
    Run 'gh' @('workflow','enable','deploy.yml','--repo',$repo)
    Run 'gh' @('workflow','run','deploy.yml','--ref','main','--repo',$repo)

    $runId = $null
    for ($i = 0; $i -lt 30 -and !$runId; $i++) {
        Start-Sleep -Seconds 5
        $runText = RunCapture 'gh' @('run','list','--repo',$repo,'--workflow','deploy.yml','--branch','main','--event','workflow_dispatch','--limit','1','--json','databaseId','--jq','.[0].databaseId')
        if ($runText -and $runText -ne 'null') { $runId = $runText.Trim() }
    }
    if (!$runId) { throw 'Could not find the deployment run after 150 seconds. Check GitHub Actions.' }

    Run 'gh' @('run','watch',$runId,'--repo',$repo,'--exit-status')
    $actualUrl = RunCapture 'gh' @('api',"repos/$repo/pages",'--jq','.html_url')
    Write-Host "[OK] Pages deployed: $actualUrl" -ForegroundColor Green
    Write-Host 'For real AI chat, run CCCC and start-bridge.cmd. See README.'
} catch {
    Write-Host "[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    Write-Host 'No force-push was performed. Existing repository history was not overwritten.'
    Write-Host 'If a previous step succeeded, this script can be run again after correcting the reported issue.'
    exit 1
}
