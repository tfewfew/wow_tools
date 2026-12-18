param(
    [Parameter(Mandatory=$true)][string]$ArchivePath,
    [Parameter(Mandatory=$true)][ValidateSet('bigfoot-titan','dbm-core','dbm-dungeons','dbm-raids-vanilla','dungeons-forever','openmap-forever','pig','questiedb-wrath','titan-bis-tooltip')][string]$ReleaseName,
    [Parameter(Mandatory=$true)][ValidateSet('titan','forerver')][string]$Flavor,
    [switch]$CheckOnly
)

$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
. (Join-Path $PSScriptRoot 'client-profiles.ps1')
Add-Type -AssemblyName System.IO.Compression.FileSystem

$releasePath = Join-Path $PSScriptRoot "$ReleaseName-release.json"
$release = Get-Content -LiteralPath $releasePath -Raw | ConvertFrom-Json
if ($Flavor -notin $release.flavors) { throw "$ReleaseName does not support $Flavor." }
$releaseLabel = "$ReleaseName $($release.version) ($Flavor)"
$package = Get-Item -LiteralPath $ArchivePath
if ((Get-FileHash -LiteralPath $package.FullName -Algorithm SHA256).Hash -ne $release.packageSha256) {
    throw "Wrong archive for $releaseLabel. Expected $($release.downloadUrl)"
}

$profile = Get-WowToolsDeploymentProfiles -RepoRoot $repo -Flavor $Flavor
$exe = Join-Path $profile.GameRoot $profile.Executable
if (-not (Test-Path -LiteralPath $exe -PathType Leaf) -or
    -not (Test-WowToolsClientVersion $profile ([Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileVersion))) {
    throw "The target must be the $Flavor client."
}

$addonsRoot = [IO.Path]::GetFullPath($profile.AddOns).TrimEnd('\')
$stage = Join-Path ([IO.Path]::GetTempPath()) ("wow-tools-$ReleaseName-$Flavor-" + [guid]::NewGuid().ToString('N'))
$backup = Join-Path (Join-Path $repo ".local-backups/$ReleaseName") (Split-Path $stage -Leaf)
$plans = @()
$written = @()
$patchPaths = @()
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
            # A packaged module can share a directory with a client-specific edition.
            $sourceRelative = if ($file.archivePath) { "$($module.Name)/$($file.archivePath)" } else { $relative }
            $entry = $archive.GetEntry("$($release.archivePrefix)$sourceRelative")
            if (-not $entry) { throw "Archive entry missing: $relative" }
            $prepared = Join-Path $stage $relative
            New-Item -ItemType Directory -Path (Split-Path $prepared -Parent) -Force | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $prepared)
            if ($file.patch) {
                $patch = Join-Path $repo $file.patch
                $patchPaths += $patch
                # A registry patch may cover several files. Apply only this staged entry.
                & git -c core.autocrlf=false -C $stage apply --whitespace=nowarn "--include=$relative" $patch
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

    if ($plans.Count -eq 0) { Write-Output "${releaseLabel}: selected files are current."; return }
    if ($CheckOnly) {
        $plans | Group-Object { ($_.Relative -split '/')[0] } | Select-Object Count, Name
        Write-Output "${releaseLabel}: verified $($plans.Count) staged files."
        return
    }

    $head = & git -C $repo rev-parse HEAD
    $branch = & git -C $repo branch --show-current
    $remoteRef = & git -C $repo ls-remote --exit-code origin refs/heads/main
    if ($LASTEXITCODE -ne 0 -or $branch -ne 'main' -or ($remoteRef -split '\s+')[0] -ne $head) {
        throw 'Publish and synchronize main before updating addons.'
    }
    & git -C $repo diff --quiet HEAD -- $PSCommandPath $releasePath @patchPaths
    if ($LASTEXITCODE -ne 0) { throw 'Commit the release plan and adaptation before deploying.' }

    foreach ($plan in $plans) {
        $replacement = $plan.Target + '.wow-tools-' + [guid]::NewGuid().ToString('N')
        try {
            if (-not $plan.Before) {
                [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($plan.Target))
            }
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
    Write-Output "${releaseLabel}: updated $($written.Count) files. Backups in $backup"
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
