$ErrorActionPreference = 'Stop'
$framework = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$compiler = Join-Path $framework 'csc.exe'
if (-not (Test-Path -LiteralPath $compiler -PathType Leaf)) {
    throw 'The .NET Framework 4.8 compiler was not found. Run this script on Windows x64 with .NET Framework 4.8 or later.'
}

$previewExecutable = Join-Path $PSScriptRoot 'tgaWatcher.exe'
$sources = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter '*.cs' | ForEach-Object { $_.FullName })
$references = @('System.Drawing.dll', 'System.Windows.Forms.dll', 'System.IO.Compression.dll', 'System.IO.Compression.FileSystem.dll')
$arguments = @('/nologo', '/target:winexe', '/platform:anycpu', '/optimize+', '/codepage:65001',
    "/win32manifest:$PSScriptRoot\app.manifest", "/out:$previewExecutable")
$arguments += $references | ForEach-Object { '/reference:' + (Join-Path $framework $_) }
& $compiler @arguments @sources
if ($LASTEXITCODE -ne 0) { throw "tgaWatcher compilation failed with exit code $LASTEXITCODE." }
Write-Output $previewExecutable
