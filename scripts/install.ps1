param()

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path $PSScriptRoot -Parent
$launcher = Join-Path $repoRoot "src\tmux-wt.ps1"

if (-not (Test-Path $launcher)) {
    Write-Error "Could not find launcher: $launcher"
    exit 1
}

& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $launcher -InstallProfiles -InstallAppShortcut
