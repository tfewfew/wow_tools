param(
    [Parameter(Mandatory=$true)][string]$ArchivePath,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
. (Join-Path $PSScriptRoot 'client-profiles.ps1')
Add-Type -AssemblyName System.IO.Compression.FileSystem

$release = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'bigfoot-titan-release.json') -Raw | ConvertFrom-Json
$package = Get-Item -LiteralPath $ArchivePath
if ((Get-FileHash -LiteralPath $package.FullName -Algorithm SHA256).Hash -ne $release.packageSha256) {
    throw "Wrong BigFoot archive. Expected $($release.downloadUrl)"
}

$profile = Get-WowToolsDeploymentProfiles -RepoRoot $repo -Flavor titan
$exe = Join-Path $profile.GameRoot $profile.Executable
if (-not (Test-Path -LiteralPath $exe -PathType Leaf) -or
    -not (Test-WowToolsClientVersion $profile ([Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileVersion))) {
    throw 'The target must be the Titan client.'
}

$addonsRoot = [IO.Path]::GetFullPath($profile.AddOns).TrimEnd('\')
$stage = Join-Path ([IO.Path]::GetTempPath()) ('wow-tools-bigfoot-' + [guid]::NewGuid().ToString('N'))
$backup = Join-Path $repo ('.local-backups\bigfoot-titan\' + (Split-Path $stage -Leaf))
$plans = @()
$written = @()
$archive = [IO.Compression.ZipFile]::OpenRead($package.FullName)
try {
    foreach ($module in $release.modules.PSObject.Properties) {
        $folder = Join-Path $addonsRoot $module.Name
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        foreach ($file in $module.Value) {
            $relative = "$($module.Name)/$($file.path)"
            $target = [IO.Path]::GetFullPath((Join-Path $addonsRoot $relative))
            if (-not $target.StartsWith($addonsRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
                throw "Path outside AddOns: $relative"
            }
            $before = $null
            if (Test-Path -LiteralPath $target -PathType Leaf) {
                $before = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
            }
            if ($before -eq $file.installedSha256) { continue }
            if ($file.originalSha256 -notcontains $before) {
                throw "Unrecognized baseline for $relative. Verify the installed module before updating it."
            }
            $entry = $archive.GetEntry("Interface/AddOns/$relative")
            if (-not $entry) { throw "Archive entry missing: $relative" }
            $prepared = Join-Path $stage $relative
            New-Item -ItemType Directory -Path (Split-Path $prepared -Parent) -Force | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $prepared)
            if ($file.patch) {
                $patch = Join-Path $repo $file.patch
                & git -c core.autocrlf=false -C $stage apply --whitespace=nowarn $patch
                if ($LASTEXITCODE -ne 0) { throw "Cannot apply the local adaptation for $relative." }
            }
            if ((Get-FileHash -LiteralPath $prepared -Algorithm SHA256).Hash -ne $file.installedSha256) {
                throw "Staged file hash differs for $relative."
            }
            $plans += [pscustomobject]@{
                Relative = $relative; Target = $target; Prepared = $prepared; Before = $before
                After = $file.installedSha256; Backup = (Join-Path $backup $relative)
            }
        }
    }

    if ($plans.Count -eq 0) { Write-Output "BigFoot $($release.version): selected files are current."; return }
    if ($CheckOnly) {
        $plans | Group-Object { ($_.Relative -split '/')[0] } | Select-Object Count, Name
        Write-Output "BigFoot $($release.version): verified $($plans.Count) staged files."
        return
    }

    $head = & git -C $repo rev-parse HEAD
    $branch = & git -C $repo branch --show-current
    $remoteRef = & git -C $repo ls-remote --exit-code origin refs/heads/main
    if ($LASTEXITCODE -ne 0 -or $branch -ne 'main' -or ($remoteRef -split '\s+')[0] -ne $head) {
        throw 'Publish and synchronize main before updating BigFoot.'
    }
    & git -C $repo diff --quiet HEAD -- skills/wow-tools/scripts/sync-bigfoot-titan.ps1 skills/wow-tools/scripts/bigfoot-titan-release.json addon_fix/titan/SpellActivationOverlay
    if ($LASTEXITCODE -ne 0) { throw 'Commit the release plan and adaptation before deploying.' }

    foreach ($plan in $plans) {
        $replacement = $plan.Target + '.wow-tools-' + [guid]::NewGuid().ToString('N')
        try {
            Copy-Item -LiteralPath $plan.Prepared -Destination $replacement
            if ($plan.Before) {
                if ((Get-FileHash -LiteralPath $plan.Target -Algorithm SHA256).Hash -ne $plan.Before) {
                    throw "Installed source changed during preparation: $($plan.Relative)"
                }
                New-Item -ItemType Directory -Path (Split-Path $plan.Backup -Parent) -Force | Out-Null
                [IO.File]::Replace($replacement, $plan.Target, $plan.Backup)
            } else {
                [IO.File]::Move($replacement, $plan.Target)
            }
            $written += $plan
            if ((Get-FileHash -LiteralPath $plan.Target -Algorithm SHA256).Hash -ne $plan.After) {
                throw "Installed file hash differs for $($plan.Relative)."
            }
        } finally {
            if (Test-Path -LiteralPath $replacement) { Remove-Item -LiteralPath $replacement -Force }
        }
    }
    Write-Output "BigFoot $($release.version): updated $($written.Count) files. Backups in $backup"
} catch {
    $failure = $_
    foreach ($plan in $written) {
        try {
            if ((Get-FileHash -LiteralPath $plan.Target -Algorithm SHA256).Hash -ne $plan.After) {
                throw 'Source changed externally during installation.'
            }
            if ($plan.Before) {
                Copy-Item -LiteralPath $plan.Backup -Destination $plan.Target -Force
            } else {
                Remove-Item -LiteralPath $plan.Target -Force
            }
        } catch {
            Write-Warning "Cannot restore $($plan.Relative). Backups in $backup. $($_.Exception.Message)"
        }
    }
    throw $failure
} finally {
    $archive.Dispose()
    if (Test-Path -LiteralPath $stage) {
        $resolvedStage = (Resolve-Path -LiteralPath $stage).Path
        if ($resolvedStage -ne [IO.Path]::GetFullPath($stage)) { throw 'Unexpected staging directory.' }
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    }
}
