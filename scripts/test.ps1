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

$mockWsl = Join-Path ([IO.Path]::GetTempPath()) "tmux-wt-mock-wsl.ps1"
@'
$ErrorActionPreference = "Stop"

function Write-Items([string] $Value) {
    if (-not $Value) {
        return
    }

    foreach ($item in ($Value -split ";")) {
        if ($item) {
            Write-Output $item
        }
    }
}

if ($args.Count -ge 2 -and $args[0] -eq "--list" -and $args[1] -eq "--quiet") {
    Write-Items $env:TMWT_TEST_INSTALLED
    exit 0
}

if ($args.Count -ge 3 -and $args[0] -eq "--list" -and $args[1] -eq "--running" -and $args[2] -eq "--quiet") {
    Write-Items $env:TMWT_TEST_RUNNING
    exit 0
}

if ($args -contains "list-sessions") {
    $sessions = $env:TMWT_TEST_SESSIONS
    if (-not $sessions) {
        exit 1
    }

    Write-Items $sessions
    exit 0
}

if ($args -contains "new-session") {
    exit 0
}

exit 1
'@ | Set-Content -Path $mockWsl -Encoding ASCII

function Invoke-MockedLauncher($Installed, $Running, $Sessions) {
    $oldInstalled = $env:TMWT_TEST_INSTALLED
    $oldRunning = $env:TMWT_TEST_RUNNING
    $oldSessions = $env:TMWT_TEST_SESSIONS

    try {
        $env:TMWT_TEST_INSTALLED = $Installed
        $env:TMWT_TEST_RUNNING = $Running
        $env:TMWT_TEST_SESSIONS = $Sessions

        return & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $launcher -WslPath $mockWsl -WtPath wt.exe -Print
    } finally {
        $env:TMWT_TEST_INSTALLED = $oldInstalled
        $env:TMWT_TEST_RUNNING = $oldRunning
        $env:TMWT_TEST_SESSIONS = $oldSessions
    }
}

function Assert-Contains($Output, [string] $Pattern, [string] $Name) {
    if (($Output -join "`n") -notmatch $Pattern) {
        throw "$Name did not include expected pattern: $Pattern`nOutput:`n$($Output -join "`n")"
    }
}

$noInstalled = Invoke-MockedLauncher "" "" ""
Assert-Contains $noInstalled "No WSL distros are installed" "no-installed state"
Write-Output "mock no installed distros ok"

$noRunning = Invoke-MockedLauncher "Ubuntu" "" ""
Assert-Contains $noRunning "No running WSL distros" "no-running state"
Assert-Contains $noRunning "wsl -d Ubuntu -- tmux" "no-running guidance"
Write-Output "mock no running distros ok"

$noSessions = Invoke-MockedLauncher "Ubuntu" "Ubuntu" ""
Assert-Contains $noSessions "No running tmux sessions" "no-session state"
Assert-Contains $noSessions "wsl -d Ubuntu -- tmux" "no-session guidance"
Write-Output "mock no tmux sessions ok"

$withSessions = Invoke-MockedLauncher "Ubuntu" "Ubuntu" "main: 1 windows (created now);work: 1 windows (created now)"
Assert-Contains $withSessions "new-tab" "session command"
Assert-Contains $withSessions "AttachSession main" "session command"
Assert-Contains $withSessions "AttachSession work" "session command"
Write-Output "mock tmux sessions ok"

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
