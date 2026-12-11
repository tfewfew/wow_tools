param(
    [Parameter(Mandatory=$true)][string]$ArchivePath,
    [switch]$CheckOnly
)

& (Join-Path $PSScriptRoot 'sync-addon-release.ps1') -ReleaseName bigfoot-titan -Flavor titan -ArchivePath $ArchivePath -CheckOnly:$CheckOnly
