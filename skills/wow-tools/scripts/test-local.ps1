param(
    [string]$Python = 'python',
    [string]$LuaModuleRoot,
    [Alias('DungeonsForeverAddOnsRoot')][string]$AddonFixAddOnsRoot,
    [ValidateSet('titan','forerver','all')][string]$AddonFixFlavor = 'forerver'
)
$ErrorActionPreference = 'Stop'
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\..'))
& (Join-Path $repo 'tools\wowAuto\tests\Compatibility.Tests.ps1')
& (Join-Path $PSScriptRoot '..\tests\ClientProfiles.Tests.ps1')
$arguments = @((Join-Path $PSScriptRoot 'check-local.py'))
if ($LuaModuleRoot) { $arguments += @('--lua-module-root', $LuaModuleRoot) }
if ($AddonFixFlavor -eq 'all') {
    if ($AddonFixAddOnsRoot) { throw 'Choose a single client for an AddOns root override.' }
    . (Join-Path $PSScriptRoot 'client-profiles.ps1')
    foreach ($profile in Get-WowToolsDeploymentProfiles -RepoRoot $repo -Flavor all) {
        $exe = Join-Path $profile.GameRoot $profile.Executable
        if (-not (Test-WowToolsClientVersion $profile ([Diagnostics.FileVersionInfo]::GetVersionInfo($exe).FileVersion))) {
            throw "Wrong client for $($profile.Flavor)."
        }
        $arguments += @('--installed-client', $profile.Flavor, $profile.AddOns)
    }
} elseif ($AddonFixAddOnsRoot) {
    $arguments += @('--addon-fix-addons-root', $AddonFixAddOnsRoot, '--addon-fix-flavor', $AddonFixFlavor)
}
& $Python @arguments
if ($LASTEXITCODE -ne 0) { throw "Source and client API checks failed with exit code $LASTEXITCODE." }
Write-Output 'PASS: local syntax, semantic compilation and interface compatibility checks.'
