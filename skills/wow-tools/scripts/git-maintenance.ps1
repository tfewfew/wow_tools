param(
    [Parameter(Mandatory)][ValidateSet('PrepareClone', 'Fetch', 'Push', 'ReadMain')][string]$Action,
    [string]$Workspace,
    [string]$IdentitySource = 'C:\code\wow_tools',
    [string]$Branch
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$gitPath = (Get-Command git -CommandType Application -TotalCount 1).Source
if (-not $PSBoundParameters.ContainsKey('Workspace')) {
    $Workspace = Join-Path $PSScriptRoot '..\..\..'
}
$workspacePath = (Resolve-Path -LiteralPath $Workspace).ProviderPath
$allowedOrigins = @(
    'git@github.com:tfewfew/wow_tools.git'
    'ssh://git@github.com/tfewfew/wow_tools.git'
    'https://github.com/tfewfew/wow_tools.git'
    'https://github.com/tfewfew/wow_tools'
)

function Assert-WowToolsOrigin {
    param([string]$Repository)

    $fetchUrls = @(& $gitPath -C $Repository remote get-url --all origin)
    if ($LASTEXITCODE -ne 0 -or $fetchUrls.Count -ne 1 -or $fetchUrls[0] -cnotin $allowedOrigins) {
        throw "Expected one wow_tools origin fetch URL in $Repository."
    }
    $pushUrls = @(& $gitPath -C $Repository remote get-url --push --all origin)
    if ($LASTEXITCODE -ne 0 -or $pushUrls.Count -ne 1 -or $pushUrls[0] -cnotin $allowedOrigins) {
        throw "Expected one wow_tools origin push URL in $Repository."
    }
}

function Test-CommitIdentity {
    # Missing identity is expected here, including native stderr in Windows PowerShell.
    $ErrorActionPreference = 'Continue'
    foreach ($identity in @('GIT_AUTHOR_IDENT', 'GIT_COMMITTER_IDENT')) {
        $null = & $gitPath -C $workspacePath -c user.useConfigOnly=true var $identity 2>$null
        if ($LASTEXITCODE -ne 0) { return $false }
    }
    return $true
}

Assert-WowToolsOrigin $workspacePath

if ($Action -eq 'PrepareClone') {
    if (Test-CommitIdentity) { return }

    $sourcePath = (Resolve-Path -LiteralPath $IdentitySource).ProviderPath
    Assert-WowToolsOrigin $sourcePath
    $missing = [ordered]@{}
    foreach ($key in @('user.name', 'user.email')) {
        $current = & $gitPath -C $workspacePath config --get $key
        if ($LASTEXITCODE -gt 1) { throw "Could not read $key in $workspacePath." }
        if (-not [string]::IsNullOrWhiteSpace($current)) { continue }

        $value = & $gitPath -C $sourcePath config --get $key
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($value)) {
            throw "Configure $key in the identity source at $sourcePath."
        }
        $missing[$key] = $value
    }
    foreach ($key in $missing.Keys) {
        & $gitPath -C $workspacePath config --local -- $key $missing[$key]
        if ($LASTEXITCODE -ne 0) { throw "Could not set $key in $workspacePath." }
    }
    if (-not (Test-CommitIdentity)) {
        throw "Git cannot resolve both author and committer identities in $workspacePath. Check Git identity settings and environment variables."
    }
    return
}

switch ($Action) {
    'Fetch' { $gitArguments = @('fetch', 'origin') }
    'ReadMain' { $gitArguments = @('ls-remote', '--exit-code', 'origin', 'refs/heads/main') }
    'Push' {
        if ([string]::IsNullOrWhiteSpace($Branch)) { throw 'Push requires -Branch.' }
        $branchRef = "refs/heads/$Branch"
        & $gitPath check-ref-format $branchRef
        if ($LASTEXITCODE -ne 0) { throw "Invalid branch name: $Branch" }
        $gitArguments = @('push', 'origin', "${branchRef}:${branchRef}")
    }
}

$maxAttempts = 3
# Windows PowerShell can wrap native stderr in an ErrorRecord after redirection.
$ErrorActionPreference = 'Continue'
for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
    $output = & $gitPath -C $workspacePath @gitArguments 2>&1
    $exitCode = $LASTEXITCODE
    foreach ($line in $output) {
        if ($line -is [System.Management.Automation.ErrorRecord]) {
            [Console]::Error.WriteLine($line.ToString())
        } else {
            Write-Output $line
        }
    }

    $dnsFailure = ($output -join "`n") -match 'Could not resolve hostname |Could not resolve host:'
    if ($exitCode -eq 0 -or -not $dnsFailure -or $attempt -eq $maxAttempts) { exit $exitCode }

    Write-Warning "Git $Action failed to resolve the remote host. Retrying ($($attempt + 1)/$maxAttempts)."
    Start-Sleep -Seconds (2 * $attempt)
}
