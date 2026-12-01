param(
    [ValidateSet('all','titan','forerver')][string]$Flavor='all',
    [string]$GameRoot,
    [string]$TitanGameRoot='C:\Program Files (x86)\World of Warcraft\_classic_titan_',
    [string]$ForerverGameRoot='C:\Program Files (x86)\World of Warcraft\_forever_'
)
$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
$status = & git -C $repo status --porcelain
if ($LASTEXITCODE -ne 0) { throw 'Cannot read Git status.' }
# Preserve the PC tool's user-saved configuration while deploying committed addons.
$unpublished = @($status | Where-Object { $_ -cnotin @(
    ' M tools/wowAuto/config.ini', 'M  tools/wowAuto/config.ini', 'MM tools/wowAuto/config.ini',
    ' M tools/wowAuto/account-tasks.config.json', 'M  tools/wowAuto/account-tasks.config.json', 'MM tools/wowAuto/account-tasks.config.json',
    ' M tools/wowAuto/rotation.config.json', 'M  tools/wowAuto/rotation.config.json', 'MM tools/wowAuto/rotation.config.json'
) })
if ($unpublished.Count) { throw 'Commit and push all deployment changes before syncing. Only local config.ini, account-tasks.config.json and rotation.config.json edits may remain.' }
$branch = & git -C $repo symbolic-ref --quiet --short HEAD
if ($LASTEXITCODE -ne 0) { throw 'A named branch is required.' }
$headCommit = & git -C $repo rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'No commit available.' }
$remoteRef = & git -C $repo ls-remote --exit-code origin "refs/heads/$branch"
if ($LASTEXITCODE -ne 0 -or -not $remoteRef) { throw 'Cannot verify remote branch. Push successfully before syncing.' }
$remoteCommit = ($remoteRef -split '\s+')[0]
if ($remoteCommit -ne $headCommit) { throw 'Local HEAD is not the current remote branch commit; push before syncing.' }

. (Join-Path $PSScriptRoot 'client-profiles.ps1')
. (Join-Path $PSScriptRoot 'migrate-bigfoot.ps1')
. (Join-Path $PSScriptRoot 'sync-lstoasts.ps1')
$profiles=@(Get-WowToolsDeploymentProfiles -RepoRoot $repo -Flavor $Flavor -GameRoot $GameRoot -TitanGameRoot $TitanGameRoot -ForerverGameRoot $ForerverGameRoot)
# Validate all requested clients and sources before writing to either installation.
foreach ($profile in $profiles) {
    $clientExe=Join-Path $profile.GameRoot $profile.Executable
    if (-not (Test-Path -LiteralPath $clientExe -PathType Leaf)) { throw "Client executable missing: $clientExe" }
    $version=[Diagnostics.FileVersionInfo]::GetVersionInfo($clientExe).FileVersion
    if (-not (Test-WowToolsClientVersion $profile $version)) { throw "Wrong client for $($profile.Flavor): $version" }
    $toc=Join-Path $profile.Source 'wow_tools.toc'
    if (-not (Test-Path -LiteralPath $toc -PathType Leaf)) { throw "Addon source missing: $toc" }
    if (-not (Select-String -LiteralPath $toc -Pattern "^## Interface:\s*$($profile.Interface)\s*$" -Quiet)) {
        throw "Source TOC does not match $($profile.Flavor) interface $($profile.Interface)."
    }
    if ($profile.Flavor -eq 'forerver' -and (Test-Path -LiteralPath (Join-Path $profile.AddOns 'Lueur') -PathType Container)) {
        $running = Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($clientExe)) -ErrorAction SilentlyContinue |
            Where-Object { $_.Path -eq $clientExe }
        if ($running) { throw 'Exit the Forever client before migrating Lueur settings.' }
    }
}
$desktop = [Environment]::GetFolderPath('Desktop')
$backup = Join-Path $repo ('.local-backups\' + [DateTime]::Now.ToString('yyyyMMdd-HHmmss-fff'))
New-Item -ItemType Directory -Path $backup -Force | Out-Null

function Copy-Verified([string]$Source, [string]$Destination, [string]$BackupName) {
    New-Item -ItemType Directory -Path (Split-Path $Destination -Parent) -Force | Out-Null
    if (Test-Path -LiteralPath $Destination) {
        New-Item -ItemType Directory -Path (Split-Path (Join-Path $backup $BackupName) -Parent) -Force | Out-Null
        Copy-Item -LiteralPath $Destination -Destination (Join-Path $backup $BackupName)
    }
    Copy-Item -LiteralPath $Source -Destination $Destination -Force
    if ((Get-FileHash -LiteralPath $Source).Hash -ne (Get-FileHash -LiteralPath $Destination).Hash) {
        throw "Copy verification failed: $Destination"
    }
}

foreach ($profile in $profiles) {
    New-Item -ItemType Directory -Path $profile.Target -Force | Out-Null
    foreach ($file in Get-ChildItem -LiteralPath $profile.Source -File -Recurse) {
        $relative=$file.FullName.Substring($profile.Source.Length + 1)
        Copy-Verified $file.FullName (Join-Path $profile.Target $relative) (Join-Path "$($profile.Flavor)\wow_tools" $relative)
    }
    $retiredToasts = Remove-WowToolsRetiredToastFiles `
        -Source (Join-Path $profile.Source 'ls_toasts') `
        -Target (Join-Path $profile.Target 'ls_toasts') `
        -BackupPath (Join-Path $backup "$($profile.Flavor)\retired-ls_toasts")
    if ($retiredToasts) { Write-Output "Archived $retiredToasts obsolete ls_Toasts files for $($profile.Flavor)." }
    # Retire the exact former login-marker module after the new TOC is verified.
    $retiredRotation=Join-Path $profile.Target 'Rotation.lua'
    if (-not (Test-Path -LiteralPath (Join-Path $profile.Source 'Rotation.lua')) -and (Test-Path -LiteralPath $retiredRotation -PathType Leaf)) {
        $retiredBackup=Join-Path $backup "$($profile.Flavor)\retired-Rotation.lua"
        Copy-Item -LiteralPath $retiredRotation -Destination $retiredBackup
        if ((Get-FileHash -LiteralPath $retiredRotation).Hash -ne (Get-FileHash -LiteralPath $retiredBackup).Hash) {throw 'Retired rotation marker backup failed.'}
        Remove-Item -LiteralPath $retiredRotation
    }
    foreach ($relative in @('raynna_bestiary\RecipeView.lua', 'prr\ItemRecipes.lua')) {
        $retiredFile = Join-Path $profile.Target $relative
        if (-not (Test-Path -LiteralPath (Join-Path $profile.Source $relative)) -and (Test-Path -LiteralPath $retiredFile -PathType Leaf)) {
            $retiredBackup = Join-Path $backup "$($profile.Flavor)\retired-recipe-view\$relative"
            New-Item -ItemType Directory -Path (Split-Path $retiredBackup -Parent) -Force | Out-Null
            Copy-Item -LiteralPath $retiredFile -Destination $retiredBackup
            if ((Get-FileHash -LiteralPath $retiredFile).Hash -ne (Get-FileHash -LiteralPath $retiredBackup).Hash) { throw "Retired recipe file backup failed: $relative" }
            Remove-Item -LiteralPath $retiredFile
        }
    }
}
& (Join-Path $PSScriptRoot 'install-desktop-shortcut.ps1') `
    -ToolRoot (Join-Path $repo 'tools\wowAuto') -DesktopPath $desktop -BackupPath (Join-Path $backup 'Desktop')

# The addon filename changed, but the saved table remains wowDetectorDB.
# Import existing on-disk settings once; never overwrite newer wow_tools settings.
foreach ($profile in $profiles) {
    $accountsPath=Join-Path $profile.GameRoot 'WTF\Account'
    if (Test-Path -LiteralPath $accountsPath) {
        foreach ($account in Get-ChildItem -LiteralPath $accountsPath -Directory) {
            $savedPath = Join-Path $account.FullName 'SavedVariables'
            $oldSettings = Join-Path $savedPath 'wowDetector.lua'
            $newSettings = Join-Path $savedPath 'wow_tools.lua'
            if ((Test-Path -LiteralPath $oldSettings) -and -not (Test-Path -LiteralPath $newSettings)) {
                Copy-Verified $oldSettings $newSettings (Join-Path "$($profile.Flavor)\SavedVariables\$($account.Name)" 'wow_tools.lua')
            }
            $chatBackup = Join-Path $backup "$($profile.Flavor)\SavedVariables\$($account.Name)\BigFootMigration"
            if (Merge-WowBigFootSettings -SavedPath $savedPath -BackupPath $chatBackup) {
                Write-Output "Migrated $($profile.Flavor) BigFoot chat settings for $($account.Name)."
            }
            $portraitBackup = Join-Path $backup "$($profile.Flavor)\SavedVariables\$($account.Name)\ForeverFacesMigration"
            if (Merge-WowForeverFacesSettings -SavedPath $savedPath -BackupPath $portraitBackup) {
                Write-Output "Migrated $($profile.Flavor) ForeverFaces settings for $($account.Name)."
            }
            if ($profile.Flavor -eq 'forerver') {
                $prrBackup = Join-Path $backup "forerver\SavedVariables\$($account.Name)\PRRMigration"
                if (Merge-WowPRRSettings -SavedPath $savedPath -BackupPath $prrBackup) {
                    Write-Output "Migrated PRR settings for $($account.Name)."
                }
                $lueurBackup = Join-Path $backup "forerver\SavedVariables\$($account.Name)\LueurMigration"
                if (Merge-WowLueurSettings -SavedPath $savedPath -BackupPath $lueurBackup) {
                    Write-Output "Migrated Lueur settings for $($account.Name)."
                }
                foreach ($realm in Get-ChildItem -LiteralPath $account.FullName -Directory) {
                    if ($realm.Name -eq 'SavedVariables') { continue }
                    foreach ($character in Get-ChildItem -LiteralPath $realm.FullName -Directory) {
                        $characterSaved = Join-Path $character.FullName 'SavedVariables'
                        $bestiaryBackup = Join-Path $backup "forerver\SavedVariables\$($account.Name)\$($realm.Name)\$($character.Name)\RaynnaBestiaryMigration"
                        if (Merge-WowRaynnaBestiarySettings -SavedPath $characterSaved -BackupPath $bestiaryBackup) {
                            Write-Output "Migrated Raynna's Bestiary settings for $($realm.Name)/$($character.Name)."
                        }
                        $lueurCharacterBackup = Join-Path $backup "forerver\SavedVariables\$($account.Name)\$($realm.Name)\$($character.Name)\LueurMigration"
                        if (Merge-WowLueurSettings -SavedPath $characterSaved -BackupPath $lueurCharacterBackup -Character) {
                            Write-Output "Migrated Lueur settings for $($realm.Name)/$($character.Name)."
                        }
                    }
                }
            }
            $vendorBackup = Join-Path $backup "$($profile.Flavor)\SavedVariables\$($account.Name)\BetterVendorUIMigration"
            if (Merge-WowBetterVendorUISettings -SavedPath $savedPath -BackupPath $vendorBackup) {
                Write-Output "Migrated $($profile.Flavor) Better Vendor UI settings for $($account.Name)."
            }
            $toastBackup = Join-Path $backup "$($profile.Flavor)\SavedVariables\$($account.Name)\LsToastsMigration"
            if (Merge-WowLsToastsSettings -SavedPath $savedPath -BackupPath $toastBackup) {
                Write-Output "Migrated $($profile.Flavor) ls_Toasts settings for $($account.Name)."
            }
        }
    }
}

# Retire standalone addons only after new files have been copied and verified.
foreach ($profile in $profiles) {
    $profileBackup=[IO.Path]::GetFullPath((Join-Path $backup $profile.Flavor))
    if ((Split-Path $profileBackup -Parent) -ne $backup) { throw 'Client backup path check failed.' }
    New-Item -ItemType Directory -Path $profileBackup -Force | Out-Null
    $legacyNames = @(Get-WowToolsRetiredAddonNames -Flavor $profile.Flavor)
    foreach ($legacyName in $legacyNames) {
        $legacyAddon = [IO.Path]::GetFullPath((Join-Path $profile.AddOns $legacyName))
        $legacyBackup = [IO.Path]::GetFullPath((Join-Path $profileBackup $legacyName))
        if ((Split-Path $legacyAddon -Parent) -ne $profile.AddOns -or
            (Split-Path $legacyBackup -Parent) -ne $profileBackup) { throw 'Legacy addon archive path check failed.' }
        if (Test-Path -LiteralPath $legacyAddon) {
            Move-Item -LiteralPath $legacyAddon -Destination $legacyBackup
        }
    }
}

foreach ($profile in $profiles) { Write-Output "Synced pushed commit $headCommit ($($profile.Flavor)) to $($profile.Target)." }
Write-Output "Desktop shortcut updated: $desktop."
Write-Output "Backups: $backup"
