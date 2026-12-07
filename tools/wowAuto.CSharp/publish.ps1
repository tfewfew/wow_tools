[CmdletBinding()]
param([string]$DotNet = 'dotnet.exe')

$ErrorActionPreference = 'Stop'

$dotnetCommand = Get-Command -Name $DotNet -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $dotnetCommand) {
    throw 'Install the .NET 10 SDK or pass its dotnet.exe path with -DotNet.'
}
$dotnetPath = $dotnetCommand.Source

$publishRoot = Join-Path $PSScriptRoot 'publish'
$desktopTarget = @{ Name = 'Desktop'; Project = 'Desktop\Desktop.csproj'; Executable = 'WowAuto.exe' }
$targets = @(
    $desktopTarget
    @{ Name = 'Cli'; Project = 'Cli\Cli.csproj'; Executable = 'wowauto-cli.exe' }
)
$publishArguments = @(
    '-c', 'Release', '-r', 'win-x64', '--self-contained', 'true',
    '-p:PublishSingleFile=true', '-p:DebugType=None'
)

function Install-PublishedExecutable([string]$Source, [string]$Destination) {
    $name = Split-Path -Leaf $Destination
    $directory = Split-Path -Parent $Destination
    $retired = Join-Path $directory ('.' + $name + '.' + [guid]::NewGuid().ToString('N') + '.previous')
    # Windows can rename the image of a running process even while it rejects overwriting the file.
    $hadPrevious = Test-Path -LiteralPath $Destination -PathType Leaf
    if ($hadPrevious) {
        [IO.File]::Move($Destination, $retired)
    }
    try {
        [IO.File]::Move($Source, $Destination)
    } catch {
        if ($hadPrevious) {
            [IO.File]::Move($retired, $Destination)
        }
        throw
    }

    $retiredPattern = '^\.' + [regex]::Escape($name) + '\.[a-f0-9]{32}\.previous$'
    Get-ChildItem -LiteralPath $directory -Force -File | Where-Object Name -Match $retiredPattern | ForEach-Object {
        # A still-running instance can hold the retired image until its next restart.
        Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
    }
}

$stage = [IO.Path]::GetFullPath((Join-Path $publishRoot ('.stage-' + [guid]::NewGuid().ToString('N'))))
if ((Split-Path -Parent $stage) -ne $publishRoot) {
    throw 'Publish staging path is outside the publish directory.'
}
$publishLock = $null
Push-Location -LiteralPath $PSScriptRoot
try {
    $sdkVersion = & $dotnetPath --version | Select-Object -Last 1
    $version = $null
    $versionPrefix = ([string]$sdkVersion).Split('-')[0]
    if ($LASTEXITCODE -ne 0 -or -not [version]::TryParse($versionPrefix, [ref]$version) -or $version.Major -lt 10) {
        throw 'Install the .NET 10 SDK or pass its dotnet.exe path with -DotNet.'
    }

    New-Item -ItemType Directory -Path $publishRoot -Force | Out-Null
    $publishLock = [IO.File]::Open((Join-Path $publishRoot '.publish.lock'), 'OpenOrCreate', 'Write', 'None')
    foreach ($target in $targets) {
        $projectPath = Join-Path $PSScriptRoot $target.Project
        $outputPath = Join-Path $stage $target.Name
        & $dotnetPath publish $projectPath @publishArguments --output $outputPath | Out-Host
        if ($LASTEXITCODE -ne 0) {
            throw "dotnet publish failed for $($target.Name) with exit code $LASTEXITCODE."
        }
        $executable = Join-Path $outputPath $target.Executable
        if (-not (Test-Path -LiteralPath $executable -PathType Leaf)) {
            throw "Published executable is missing at $executable."
        }
    }
    $executables = foreach ($target in $targets) {
        $buildDirectory = Join-Path $stage $target.Name
        $outputPath = Join-Path $publishRoot $target.Name
        New-Item -ItemType Directory -Path $outputPath -Force | Out-Null
        foreach ($entry in Get-ChildItem -LiteralPath $buildDirectory -Force) {
            if ($entry.Name -ne $target.Executable) {
                Copy-Item -LiteralPath $entry.FullName -Destination $outputPath -Recurse -Force
            }
        }
        $destination = Join-Path $outputPath $target.Executable
        Install-PublishedExecutable (Join-Path $buildDirectory $target.Executable) $destination
        $destination
    }

    $desktopPath = [Environment]::GetFolderPath('Desktop')
    if (-not $desktopPath) {
        throw 'Windows did not report a desktop folder for the current user.'
    }
    $desktopOutput = Join-Path $publishRoot $desktopTarget.Name
    $desktopExecutable = Join-Path $desktopOutput $desktopTarget.Executable
    $shortcutPath = Join-Path $desktopPath 'wowAuto C#.lnk'
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $desktopExecutable
    $shortcut.WorkingDirectory = $desktopOutput
    $shortcut.Description = 'Launch the wowAuto desktop client'
    $shortcut.Save()
    $saved = $shell.CreateShortcut($shortcutPath)
    if ($saved.TargetPath -ne $desktopExecutable -or $saved.WorkingDirectory -ne $desktopOutput) {
        throw 'The wowAuto desktop shortcut could not be verified.'
    }
    Write-Host "Desktop shortcut saved at $shortcutPath"
    $executables
}
finally {
    if (Test-Path -LiteralPath $stage -PathType Container) {
        Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($publishLock) {
        $publishLock.Dispose()
    }
    Pop-Location
}
