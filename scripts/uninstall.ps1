param()

$ErrorActionPreference = "Stop"

$settingsCandidates = @(
    (Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"),
    (Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"),
    (Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\settings.json")
)

$settingsPath = @($settingsCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1)
if ($settingsPath) {
    $backupPath = "$settingsPath.tmux-wt-uninstall.bak"
    Copy-Item -Path $settingsPath -Destination $backupPath -Force
    $settings = Get-Content -Raw $settingsPath | ConvertFrom-Json

    if ($settings.profiles -and $settings.profiles.list) {
        $settings.profiles.list = @($settings.profiles.list | Where-Object { $_.name -notlike "tmux-wt*" })
        $settings | ConvertTo-Json -Depth 100 | Set-Content -Path $settingsPath -Encoding UTF8
        Write-Output "Removed tmux-wt profiles from Windows Terminal settings."
        Write-Output "Backup: $backupPath"
    }
}

$shortcutPath = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\tmux-wt.lnk"
if (Test-Path $shortcutPath) {
    Remove-Item -Path $shortcutPath -Force
    Write-Output "Removed Start Menu shortcut: $shortcutPath"
}

$installDir = Join-Path $env:LOCALAPPDATA "tmux-wt"
if (Test-Path $installDir) {
    Remove-Item -Path $installDir -Recurse -Force
    Write-Output "Removed install directory: $installDir"
}
