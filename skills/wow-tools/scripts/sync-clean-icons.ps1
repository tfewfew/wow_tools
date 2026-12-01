param(
    [Parameter(Mandatory=$true)][string]$ArchivePath,
    [ValidateSet('all','titan','forerver')][string]$Flavor = 'all',
    [switch]$Matte,
    [string]$Python = 'python',
    [switch]$VerifyOnly,
    [switch]$Pixel
)

$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
. (Join-Path $PSScriptRoot 'client-profiles.ps1')
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Test-IconDirectory([string]$Path, $Entries, [switch]$VerifyContent) {
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    if ([IO.Directory]::GetFileSystemEntries($Path).Length -ne $Entries.Count) { return $false }
    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        foreach ($item in $Entries.GetEnumerator()) {
            $file = [IO.FileInfo]::new((Join-Path $Path $item.Key))
            if (-not $file.Exists -or $file.Length -ne $item.Value.Length -or
                ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
            if ($VerifyContent) {
                $installed = $file.OpenRead()
                try { $installedHash = [BitConverter]::ToString($sha256.ComputeHash($installed)) }
                finally { $installed.Dispose() }
                $original = $item.Value.Open()
                try { $originalHash = [BitConverter]::ToString($sha256.ComputeHash($original)) }
                finally { $original.Dispose() }
                if ($installedHash -ne $originalHash) { return $false }
            }
        }
        return $true
    } finally { $sha256.Dispose() }
}

$release = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'clean-icons-release.json') -Raw | ConvertFrom-Json
$archiveFile = Get-Item -LiteralPath $ArchivePath
if ($Matte -and $Pixel) { throw 'Choose one icon style.' }
if ($archiveFile.PSIsContainer) { throw "Expected an icon ZIP: $ArchivePath" }

$variant = "Clean Icons $($release.version)"
if ($Pixel) {
    if ($Flavor -eq 'all') { throw 'Select the client matching the pixel archive with -Flavor.' }
    $manifest = Get-Content -LiteralPath ($archiveFile.FullName + '.json') -Raw | ConvertFrom-Json
    if ($manifest.flavor -cne $Flavor -or $manifest.sourceVersion -cne $release.version -or
        $manifest.sourceSha256 -ne $release.sha256 -or $manifest.textureCount -ne $release.textureCount -or
        $manifest.format -cne 'rgba-tga' -or $manifest.pixelSize -lt 1) {
        throw "Pixel archive metadata does not match Clean Icons $($release.version) for $Flavor."
    }
    if ((Get-FileHash -LiteralPath $archiveFile.FullName -Algorithm SHA256).Hash -ne $manifest.outputSha256) {
        throw "Pixel archive SHA-256 mismatch: $ArchivePath"
    }
    $variant += " Pixel $($manifest.pixelSize)px"
} elseif (-not $Matte -and (Get-FileHash -LiteralPath $archiveFile.FullName -Algorithm SHA256).Hash -ne $release.sha256) {
    throw "Archive SHA-256 does not match Clean Icons $($release.version). Expected: $($release.downloadUrl)"
}

$profiles = @(Get-WowToolsDeploymentProfiles -RepoRoot $repo -Flavor $Flavor)
foreach ($profile in $profiles) {
    $exe = Join-Path $profile.GameRoot $profile.Executable
    if (-not (Test-Path -LiteralPath $exe -PathType Leaf)) { throw "Client executable missing: $exe" }
    if (-not (Test-WowToolsClientVersion $profile ([Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileVersion))) {
        throw "Wrong client for $($profile.Flavor): $exe"
    }
    $interface = Get-Item -LiteralPath (Split-Path $profile.AddOns -Parent)
    if (-not $interface.PSIsContainer -or ($interface.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "Unexpected Interface directory: $interface"
    }
    $profile | Add-Member NoteProperty IconsPath (Join-Path $interface.FullName 'ICONS')
    if (Test-Path -LiteralPath $profile.IconsPath) {
        $existing = Get-Item -LiteralPath $profile.IconsPath -Force
        if (-not $existing.PSIsContainer -or ($existing.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Unexpected ICONS directory: $($profile.IconsPath)"
        }
    }
}

$iconMaker = Join-Path $repo 'tools\IconMaker'
if ($Matte) {
    $variant += ' Matte'
    & $Python (Join-Path $iconMaker 'src\tool_soft\matte-clean-icons.py') $archiveFile.FullName --flavor $Flavor
    if ($LASTEXITCODE -ne 0) { throw "Failed to prepare $variant." }
}

$backupRoot = Join-Path $repo ('.local-backups\' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss-fff') + '-clean-icons')
foreach ($profile in $profiles) {
    $installArchive = $archiveFile.FullName
    if ($Matte) {
        $installArchive = Join-Path $iconMaker "artifect\tool_soft\$($profile.Flavor)\CleanIcons-$($release.version)-Matte.zip"
    }
    $archive = [IO.Compression.ZipFile]::OpenRead($installArchive)
    try {
        $entries = @{}
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName -ceq 'ICONS/') { continue }
            if ($entry.FullName -notmatch '^ICONS/([^/\\]+\.tga)$' -or $entry.Length -le 0 -or
                $entry.Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or $entries.ContainsKey($entry.Name)) {
                throw "Unexpected or duplicate icon entry: $($entry.FullName)"
            }
            $entries.Add($entry.Name, $entry)
        }
        if ($entries.Count -ne $release.textureCount -or $entries.Count -eq 0) { throw 'Unexpected texture count.' }

        $target = $profile.IconsPath
        if (Test-IconDirectory $target $entries -VerifyContent) {
            Write-Output "$variant already verified ($($profile.Flavor)): $target"
            continue
        }
        if ($VerifyOnly) { throw "Installed icons differ from $($variant): $target" }

        $parent = Split-Path $target -Parent
        $stage = [IO.Path]::GetFullPath((Join-Path $parent ('ICONS.stage-' + [guid]::NewGuid().ToString('N'))))
        $backup = [IO.Path]::GetFullPath((Join-Path $backupRoot "$($profile.Flavor)\ICONS"))
        if ((Split-Path $stage -Parent) -ne $parent -or
            (Split-Path (Split-Path $backup -Parent) -Parent) -ne $backupRoot) { throw 'Icon staging or backup path check failed.' }
        [IO.Directory]::CreateDirectory($stage) | Out-Null
        try {
            foreach ($item in $entries.GetEnumerator()) {
                [IO.Compression.ZipFileExtensions]::ExtractToFile($item.Value, (Join-Path $stage $item.Key), $false)
            }
            if (-not (Test-IconDirectory $stage $entries)) { throw "Staged texture verification failed: $stage" }

            if (Test-Path -LiteralPath $target) {
                [IO.Directory]::CreateDirectory((Split-Path $backup -Parent)) | Out-Null
                [IO.Directory]::Move($target, $backup)
                Write-Output "Archived previous icons: $backup"
            }
            try { [IO.Directory]::Move($stage, $target) }
            catch {
                if ((Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $target)) {
                    [IO.Directory]::Move($backup, $target)
                }
                throw
            }
            Write-Output "Installed $variant ($($profile.Flavor)): $target"
        } finally {
            if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse }
        }
    } finally { $archive.Dispose() }
}
