<#
    Trigger the "VPN Gate Node Check" workflow through the GitHub API.

    This exists because scheduled and push events currently do not fire for
    this repository, so workflow_dispatch is the only reliable trigger.
    The GitHub token is obtained from the local git credential helper;
    no secret is stored in this file.

    Usage:
        powershell -NoProfile -ExecutionPolicy Bypass -File scripts\dispatch-check.ps1
#>
[CmdletBinding()]
param(
    [string]$Repo = 'songsong17x/gate',
    [string]$Workflow = 'check.yml',
    [string]$Ref = 'main',
    [string]$Proxy = ''
)

$ErrorActionPreference = 'Stop'

$logDir = Join-Path $env:LOCALAPPDATA 'gate-dispatch'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$logFile = Join-Path $logDir 'dispatch.log'

function Write-Log {
    param([string]$Message)
    $line = '{0} {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Message
    Add-Content -Path $logFile -Value $line -Encoding UTF8
}

try {
    $env:GIT_TERMINAL_PROMPT = '0'
    $cred = ("protocol=https`nhost=github.com`n`n" | & git credential fill 2>$null)
    $token = ($cred | Select-String '^password=').Line
    if ($token) { $token = $token -replace '^password=', '' }
    if (-not $token) { throw 'No GitHub credential found (git credential fill returned empty).' }

    $headers = @{
        Authorization = "Bearer $token"
        Accept        = 'application/vnd.github+json'
        'User-Agent'  = 'gate-dispatch'
    }
    $uri = "https://api.github.com/repos/$Repo/actions/workflows/$Workflow/dispatches"
    $body = @{ ref = $Ref } | ConvertTo-Json -Compress

    $request = @{
        Uri         = $uri
        Method      = 'Post'
        Headers     = $headers
        Body        = $body
        ContentType = 'application/json'
        TimeoutSec  = 30
    }
    if ($Proxy) { $request.Proxy = $Proxy }

    Invoke-RestMethod @request | Out-Null
    Write-Log "OK   dispatched $Workflow on $Repo@$Ref"
}
catch {
    Write-Log ('FAIL ' + $_.Exception.Message)
    Write-Output ('FAIL ' + $_.Exception.Message)
    exit 1
}