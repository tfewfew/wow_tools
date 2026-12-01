param(
    [Parameter(Mandatory, Position = 0)]
    [string]$AudioDirectory
)

$ErrorActionPreference = 'Stop'
$python = $env:QUESTECHO_AUDIO_PYTHON
if (-not $python) {
    $profileDirectory = [Environment]::GetFolderPath('UserProfile')
    $localPython = Join-Path $profileDirectory '.cache\codex-runtimes\codex-primary-runtime\dependencies\python\python.exe'
    if (Test-Path -LiteralPath $localPython -PathType Leaf) {
        $python = $localPython
    } else {
        $python = (Get-Command python.exe -CommandType Application).Source
    }
}

& $python (Join-Path $PSScriptRoot 'normalize.py') $AudioDirectory
exit $LASTEXITCODE
