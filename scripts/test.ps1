param()

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path $PSScriptRoot -Parent
$scripts = @(
    "src\tmux-wt.ps1",
    "scripts\install.ps1",
    "scripts\uninstall.ps1"
)

foreach ($relativePath in $scripts) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path $path)) {
        throw "Missing script: $relativePath"
    }

    $null = [scriptblock]::Create((Get-Content -Raw $path))
    Write-Output "parse ok: $relativePath"
}

$requiredFiles = @(
    "README.md",
    "LICENSE",
    "assets\tmux.ico",
    "assets\tmux-logo.svg",
    "assets\README.md",
    "config\tmux-wrapper.conf",
    "bin\tmux-wt.cmd"
)

foreach ($relativePath in $requiredFiles) {
    $path = Join-Path $repoRoot $relativePath
    if (-not (Test-Path $path)) {
        throw "Missing file: $relativePath"
    }

    Write-Output "file ok: $relativePath"
}

$launcher = Join-Path $repoRoot "src\tmux-wt.ps1"
$distros = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $launcher -ListDistros
if ($LASTEXITCODE -ne 0) {
    throw "-ListDistros failed"
}

Write-Output "list distros ok"

$runningDistros = & wsl.exe --list --running --quiet 2>$null
if ($LASTEXITCODE -eq 0 -and @($runningDistros | Where-Object { $_ }).Count -gt 0) {
    $printNew = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $launcher -PrintNewSession
    if ($LASTEXITCODE -ne 0) {
        throw "-PrintNewSession failed"
    }

    if (($printNew -join "`n") -notmatch "tmux new-session") {
        throw "-PrintNewSession output did not include expected tmux command"
    }

    Write-Output "print new session ok"
} else {
    Write-Output "print new session skipped: no running WSL distro"
}

Write-Output "all tests passed"
