param(
    [string[]] $Distro,
    [string] $Profile = $env:TMWT_PROFILE,
    [string] $StartDirectory = $env:TMWT_START_DIRECTORY,
    [string] $WtPath = $env:TMWT_WT,
    [string] $WslPath = $(if ($env:TMWT_WSL) { $env:TMWT_WSL } else { "wsl.exe" }),
    [switch] $Print,
    [switch] $PrintNewSession,
    [switch] $NewSession,
    [string] $AttachSession,
    [switch] $Refresh,
    [switch] $ChooseNewSession,
    [switch] $ShowGuidance,
    [string] $GuidanceTitle,
    [string] $GuidanceLinesBase64,
    [switch] $ListDistros,
    [switch] $InstallProfiles,
    [switch] $InstallAppShortcut,
    [string] $SessionPrefix = $(if ($env:TMWT_SESSION_PREFIX) { $env:TMWT_SESSION_PREFIX } else { "wt" })
)

$ErrorActionPreference = "Stop"

if ($env:USERPROFILE) {
    Set-Location $env:USERPROFILE
}

function Fail([string] $Message) {
    Write-Error "tmux-wt: $Message"
    exit 1
}

function Show-Guidance([string] $Title, [string[]] $Lines) {
    Write-Host ""
    Write-Host "tmux-wt: $Title" -ForegroundColor Yellow
    Write-Host ""
    foreach ($line in $Lines) {
        Write-Host $line
    }
    Write-Host ""
    Write-Host "Press Enter to close this window..."
    [void][Console]::ReadLine()
    exit 0
}

if ($ShowGuidance) {
    $lines = @()
    if ($GuidanceLinesBase64) {
        $text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($GuidanceLinesBase64))
        $lines = @($text -split "`n")
    }

    Show-Guidance $GuidanceTitle $lines
}

function Show-GuidanceWindow([string] $Title, [string[]] $Lines) {
    $scriptPath = Get-LaunchScriptPath
    $encodedLines = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($Lines -join "`n")))
    Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoProfile",
        "-ExecutionPolicy", "Bypass",
        "-File", $scriptPath,
        "-ShowGuidance",
        "-GuidanceTitle", $Title,
        "-GuidanceLinesBase64", $encodedLines
    ) | Out-Null
    exit 0
}

function Open-Guidance([string] $Title, [string[]] $Lines) {
    if ($Print -or $PrintNewSession -or $ListDistros) {
        Show-Guidance $Title $Lines
    }

    Show-GuidanceWindow $Title $Lines
}

function Find-WindowsTerminal {
    if ($WtPath) {
        return $WtPath
    }

    $cmd = Get-Command "wt.exe" -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    $cmd = Get-Command "wt" -ErrorAction SilentlyContinue
    if ($cmd) {
        return $cmd.Source
    }

    Open-Guidance "Windows Terminal was not found" @(
        "Install Windows Terminal from Microsoft Store or winget.",
        "",
        "winget install --id Microsoft.WindowsTerminal -e",
        "",
        "Then run tmux-wt again."
    )
}

function Clean-WslLine([string] $Line) {
    $clean = $Line -replace "`0", ""
    $clean = $clean -replace [string][char]0xfeff, ""
    $clean = $clean.Trim()

    if ($clean.StartsWith("*")) {
        $clean = $clean.Substring(1).Trim()
    }

    return $clean.Trim('"').Trim("'").Trim()
}

function Get-InstalledDistros {
    $lines = & $WslPath --list --quiet 2>$null
    if ($LASTEXITCODE -ne 0) {
        Open-Guidance "WSL is not available" @(
            "tmux-wt needs WSL because tmux runs inside Linux.",
            "",
            "Install WSL and a distro, then install tmux in that distro:",
            "",
            "wsl --install",
            "wsl -d <distro> -- sudo apt update",
            "wsl -d <distro> -- sudo apt install tmux"
        )
    }

    return @($lines | ForEach-Object { Clean-WslLine $_ } | Where-Object { $_ } | Sort-Object)
}

function Get-RunningDistros {
    $lines = & $WslPath --list --running --quiet 2>$null
    if ($LASTEXITCODE -ne 0) {
        Open-Guidance "WSL is not available" @(
            "tmux-wt could not query running WSL distros.",
            "",
            "Check WSL with:",
            "",
            "wsl --status",
            "wsl --list --verbose"
        )
    }

    return @($lines | ForEach-Object { Clean-WslLine $_ } | Where-Object { $_ } | Sort-Object)
}

function Get-TmuxSessions([string] $DistroName) {
    $oldErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $lines = & $WslPath -d $DistroName -- tmux list-sessions 2>$null
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $oldErrorActionPreference
    if ($exitCode -ne 0) {
        return @()
    }

    return @(
        $lines |
            ForEach-Object {
                $line = $_.Trim()
                if ($line -match "^([^:]+):") {
                    $Matches[1]
                }
            } |
            Where-Object { $_ }
    )
}

function Get-DetachedTmuxSessions([string] $DistroName) {
    $oldErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $lines = & $WslPath -d $DistroName -- tmux list-sessions 2>$null
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $oldErrorActionPreference
    if ($exitCode -ne 0) {
        return @()
    }

    return @(
        $lines |
            Where-Object { $_ -notmatch "\battached\)" } |
            ForEach-Object {
                $line = $_.Trim()
                if ($line -match "^([^:]+):") {
                    $Matches[1]
                }
            } |
            Where-Object { $_ }
    )
}

function Add-TabArgs([System.Collections.Generic.List[string]] $ArgsList, [string] $DistroName, [string] $SessionName) {
    if ($ArgsList.Count -gt 0) {
        $ArgsList.Add(";")
    }

    $title = if ($Distro.Count -gt 1 -or -not $Distro) { "$DistroName`: $SessionName" } else { $SessionName }
    $scriptPath = Get-LaunchScriptPath

    $ArgsList.Add("new-tab")
    $ArgsList.Add("--title")
    $ArgsList.Add($title)

    if ($Profile) {
        $ArgsList.Add("--profile")
        $ArgsList.Add($Profile)
    }

    if ($StartDirectory) {
        $ArgsList.Add("--startingDirectory")
        $ArgsList.Add($StartDirectory)
    }

    $ArgsList.Add("powershell.exe")
    $ArgsList.Add("-NoProfile")
    $ArgsList.Add("-ExecutionPolicy")
    $ArgsList.Add("Bypass")
    $ArgsList.Add("-File")
    $ArgsList.Add($scriptPath)
    $ArgsList.Add("-AttachSession")
    $ArgsList.Add($SessionName)
    $ArgsList.Add("-Distro")
    $ArgsList.Add($DistroName)
}

function New-SessionName {
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss-fff"
    return "$SessionPrefix-$stamp"
}

function Select-DistroForNewSession {
    if ($Distro -and $Distro.Count -gt 0) {
        return @($Distro | Sort-Object)[0]
    }

    $running = @(Get-RunningDistros)
    if ($running.Count -eq 0) {
        Open-Guidance "No running WSL distro" @(
            "Start a WSL distro first, then create a tmux session.",
            "",
            "Example:",
            "",
            "wsl -d <distro>",
            "sudo apt install tmux"
        )
    }

    return $running[0]
}

function Start-NewTmuxSession {
    $targetDistro = Select-DistroForNewSession
    $sessionName = New-SessionName

    if ($PrintNewSession) {
        Write-Output "Distro: $targetDistro"
        Write-Output "Session: $sessionName"
        Write-Output "Command: $WslPath -d $targetDistro -- tmux new-session -d -s $sessionName; tmux attach-session -t =$sessionName"
        exit 0
    }

    $oldErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $WslPath -d $targetDistro -- tmux new-session -d -s $sessionName 2>$null
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $oldErrorActionPreference
    if ($exitCode -ne 0) {
        Open-Guidance "Could not create tmux session" @(
            "tmux may not be installed in WSL distro '$targetDistro'.",
            "",
            "Install it with:",
            "",
            "wsl -d $targetDistro -- sudo apt update",
            "wsl -d $targetDistro -- sudo apt install tmux"
        )
    }

    & $WslPath -d $targetDistro -- tmux attach-session -t "=$sessionName"
    exit $LASTEXITCODE
}

function New-TmuxSessionInDistro([string] $DistroName) {
    $sessionName = New-SessionName
    $oldErrorActionPreference = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    & $WslPath -d $DistroName -- tmux new-session -d -s $sessionName 2>$null
    $exitCode = $LASTEXITCODE
    $ErrorActionPreference = $oldErrorActionPreference
    if ($exitCode -ne 0) {
        Show-Guidance "Could not create tmux session" @(
            "tmux may not be installed in WSL distro '$DistroName'.",
            "",
            "Install it with:",
            "",
            "wsl -d $DistroName -- sudo apt update",
            "wsl -d $DistroName -- sudo apt install tmux"
        )
    }

    return $sessionName
}

function Read-DistroSelection($Distros, $Running) {
    $selected = 0
    $top = [Console]::CursorTop

    while ($true) {
        [Console]::SetCursorPosition(0, $top)
        for ($i = 0; $i -lt $Distros.Count; $i++) {
            $state = if ($Running.ContainsKey($Distros[$i])) { "up" } else { "off" }
            $prefix = if ($i -eq $selected) { "> " } else { "  " }
            $line = "{0}{1} [{2}]" -f $prefix, $Distros[$i], $state
            $padding = " " * [Math]::Max(0, [Console]::WindowWidth - $line.Length - 1)

            if ($i -eq $selected) {
                Write-Host ($line + $padding) -ForegroundColor Black -BackgroundColor Gray
            } else {
                Write-Host ($line + $padding)
            }
        }

        $hint = "Use Up/Down, Enter to choose, Esc to quit."
        $padding = " " * [Math]::Max(0, [Console]::WindowWidth - $hint.Length - 1)
        Write-Host ($hint + $padding)

        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            "UpArrow" {
                if ($selected -gt 0) {
                    $selected--
                } else {
                    $selected = $Distros.Count - 1
                }
            }
            "DownArrow" {
                if ($selected -lt ($Distros.Count - 1)) {
                    $selected++
                } else {
                    $selected = 0
                }
            }
            "Enter" {
                return $Distros[$selected]
            }
            "Escape" {
                exit 0
            }
        }
    }
}

function Start-DistroChooserForNewSession {
    $installed = @(
        if ($Distro -and $Distro.Count -gt 0) {
            $Distro | Sort-Object
        } else {
            Get-InstalledDistros
        }
    )

    if ($installed.Count -eq 0) {
        Show-Guidance "No WSL distros are installed" @(
            "tmux-wt needs at least one WSL distro with tmux installed.",
            "",
            "Install WSL and a distro:",
            "",
            "wsl --install",
            "",
            "Then install tmux inside the distro:",
            "",
            "wsl -d <distro> -- sudo apt update",
            "wsl -d <distro> -- sudo apt install tmux"
        )
    }

    $running = @{}
    foreach ($d in Get-RunningDistros) {
        $running[$d] = $true
    }

    Write-Host ""
    Write-Host "tmux-wt: create a new tmux session" -ForegroundColor Yellow
    Write-Host ""
    $targetDistro = Read-DistroSelection $installed $running

    $sessionName = New-TmuxSessionInDistro $targetDistro
    & $WslPath -d $targetDistro -- tmux attach-session -t "=$sessionName"
    exit $LASTEXITCODE
}

function Show-DistroChooserWindowForNewSession {
    $scriptPath = Get-LaunchScriptPath
    $wt = Find-WindowsTerminal
    $args = New-Object "System.Collections.Generic.List[string]"
    $args.Add("new-tab")
    $args.Add("--title")
    $args.Add("tmux-wt: new session")
    if ($Profile) {
        $args.Add("--profile")
        $args.Add($Profile)
    }
    if ($StartDirectory) {
        $args.Add("--startingDirectory")
        $args.Add($StartDirectory)
    }
    $args.Add("powershell.exe")
    $args.Add("-NoProfile")
    $args.Add("-ExecutionPolicy")
    $args.Add("Bypass")
    $args.Add("-File")
    $args.Add($scriptPath)
    $args.Add("-ChooseNewSession")

    & $wt @args | Out-Null
    exit 0
}

function Start-AttachTmuxSession {
    if (-not $AttachSession) {
        Fail "missing tmux session name"
    }

    $targetDistro = Select-DistroForNewSession
    & $WslPath -d $targetDistro -- tmux attach-session -t "=$AttachSession"
    exit $LASTEXITCODE
}

function Start-RefreshSessions {
    $wt = Find-WindowsTerminal
    $distros = if ($Distro -and $Distro.Count -gt 0) { @($Distro) } else { @(Get-RunningDistros) }
    if ($distros.Count -eq 0) {
        exit 0
    }

    $tabs = New-Object "System.Collections.Generic.List[string]"
    foreach ($d in $distros) {
        foreach ($session in Get-DetachedTmuxSessions $d) {
            Add-TabArgs $tabs $d $session
        }
    }

    if ($tabs.Count -eq 0) {
        exit 0
    }

    & $wt @tabs
    exit $LASTEXITCODE
}

function Quote-NativeArg([string] $Value) {
    if ($Value -notmatch '[\s";]') {
        return $Value
    }

    $escaped = $Value.Replace("\", "\\").Replace('"', '\"')
    return '"' + $escaped + '"'
}

function Get-ThisScriptPath {
    if ($PSCommandPath) {
        return $PSCommandPath
    }

    return $MyInvocation.MyCommand.Path
}

function ConvertTo-CommandLineArg([string] $Value) {
    return '"' + $Value.Replace('"', '\"') + '"'
}

function New-ProfileGuid([string] $Name) {
    $namespace = [Guid]"2f5a08a5-51aa-4e2e-82bb-9f4327d88c62"
    $bytes = New-Object byte[] 16
    [Array]::Copy($namespace.ToByteArray(), $bytes, 16)
    $nameBytes = [Text.Encoding]::UTF8.GetBytes($Name)

    for ($i = 0; $i -lt $nameBytes.Length; $i++) {
        $bytes[$i % 16] = $bytes[$i % 16] -bxor $nameBytes[$i]
    }

    $bytes[7] = ($bytes[7] -band 0x0f) -bor 0x50
    $bytes[8] = ($bytes[8] -band 0x3f) -bor 0x80
    return ([Guid]::new($bytes)).ToString("B")
}

function New-TmuxWtProfile([string] $Name, [string] $CommandLine, [string] $GuidSeed) {
    $icon = if ($script:InstalledIconPath) { $script:InstalledIconPath } else { "ms-appx:///ProfileIcons/{9acb9455-ca41-5af7-950f-6bca1bc9722f}.png" }

    return [ordered]@{
        guid = New-ProfileGuid $GuidSeed
        name = $Name
        commandline = $CommandLine
        closeOnExit = "always"
        hidden = $false
        icon = $icon
    }
}

function Get-InstallScriptPath {
    $base = Join-Path $env:LOCALAPPDATA "tmux-wt"
    return Join-Path $base "tmux-wt.ps1"
}

function Get-ShortcutScriptPath {
    $base = Join-Path $env:LOCALAPPDATA "tmux-wt"
    return Join-Path $base "tmux-wt.vbs"
}

function Get-InstallIconPath {
    $base = Join-Path $env:LOCALAPPDATA "tmux-wt"
    return Join-Path $base "tmux.ico"
}

function Get-LaunchScriptPath {
    $installed = Get-InstallScriptPath
    if (Test-Path $installed) {
        return $installed
    }

    return Get-ThisScriptPath
}

function Install-LocalLauncherCopy {
    $sourcePath = Get-ThisScriptPath
    if (-not $sourcePath) {
        Fail "could not determine script path"
    }

    $targetPath = Get-InstallScriptPath
    New-Item -ItemType Directory -Path (Split-Path $targetPath) -Force | Out-Null
    Copy-Item -Path $sourcePath -Destination $targetPath -Force
    return $targetPath
}

function Install-IconCopy {
    $sourcePath = Join-Path (Split-Path $PSScriptRoot -Parent) "assets\tmux.ico"
    if (-not (Test-Path $sourcePath)) {
        return $null
    }

    $targetPath = Get-InstallIconPath
    New-Item -ItemType Directory -Path (Split-Path $targetPath) -Force | Out-Null
    Copy-Item -Path $sourcePath -Destination $targetPath -Force
    return $targetPath
}

function Install-ShortcutLauncherScript([string] $PowerShellScriptPath) {
    $scriptPath = Get-ShortcutScriptPath
    New-Item -ItemType Directory -Path (Split-Path $scriptPath) -Force | Out-Null

    $escapedPath = $PowerShellScriptPath.Replace("""", """""")
    $content = @"
Set shell = CreateObject("WScript.Shell")
shell.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""$escapedPath""", 0, False
"@

    Set-Content -Path $scriptPath -Value $content -Encoding ASCII
    return $scriptPath
}

function Install-TerminalProfiles {
    $scriptPath = Install-LocalLauncherCopy
    $script:InstalledIconPath = Install-IconCopy

    $ps = "powershell.exe"
    $quotedScript = ConvertTo-CommandLineArg $scriptPath
    $refreshCommand = "$ps -NoProfile -ExecutionPolicy Bypass -File $quotedScript -Refresh"
    $profiles = @(
        New-TmuxWtProfile "tmux-wt: refresh sessions" $refreshCommand "tmux-wt:refresh"
    )

    foreach ($d in Get-InstalledDistros) {
        $quotedDistro = ConvertTo-CommandLineArg $d
        $command = "$ps -NoProfile -ExecutionPolicy Bypass -File $quotedScript -NewSession -Distro $quotedDistro"
        $profiles += New-TmuxWtProfile "tmux-wt: $d/new session" $command "tmux-wt:new-session:$d"
    }

    Install-ProfilesIntoTerminalSettings $profiles
    Remove-StaleProfileFragment
    if ($InstallAppShortcut) {
        Install-AppShortcut $scriptPath
    }

    Write-Output "Installed launcher:"
    Write-Output $scriptPath
    Write-Output ""
    Write-Output "Restart Windows Terminal to reload profiles."
    Write-Output "Windows Terminal default profile was left unchanged."
}

function Remove-JsonComments([string] $Text) {
    $withoutBlockComments = [Regex]::Replace($Text, "/\*.*?\*/", "", "Singleline")
    return [Regex]::Replace($withoutBlockComments, "(?m)^\s*//.*$", "")
}

function Get-TerminalSettingsPaths {
    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"),
        (Join-Path $env:LOCALAPPDATA "Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json"),
        (Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\settings.json")
    )

    return @($candidates | Where-Object { Test-Path $_ })
}

function Get-PrimaryTerminalSettingsPath {
    $settingsPaths = @(Get-TerminalSettingsPaths)
    if ($settingsPaths.Count -eq 0) {
        Fail "could not find Windows Terminal settings.json"
    }

    return $settingsPaths[0]
}

function Read-TerminalSettings([string] $SettingsPath) {
    $raw = Get-Content -Path $SettingsPath -Raw
    return Remove-JsonComments $raw | ConvertFrom-Json
}

function Backup-TerminalSettings([string] $SettingsPath) {
    $backupPath = "$SettingsPath.tmux-wt.bak"
    Copy-Item -Path $SettingsPath -Destination $backupPath -Force
    return $backupPath
}

function Write-TerminalSettings([string] $SettingsPath, $Settings) {
    $Settings | ConvertTo-Json -Depth 100 | Set-Content -Path $SettingsPath -Encoding UTF8
}

function Ensure-Property($Object, [string] $Name, $Value) {
    if ($Object.PSObject.Properties.Name -contains $Name) {
        $Object.$Name = $Value
    } else {
        $Object | Add-Member -NotePropertyName $Name -NotePropertyValue $Value
    }
}

function Install-ProfilesIntoTerminalSettings($Profiles) {
    $settingsPath = Get-PrimaryTerminalSettingsPath
    $settings = Read-TerminalSettings $settingsPath
    $backupPath = Backup-TerminalSettings $settingsPath

    if (-not ($settings.PSObject.Properties.Name -contains "profiles") -or -not $settings.profiles) {
        Ensure-Property $settings "profiles" ([pscustomobject]@{})
    }

    if (-not ($settings.profiles.PSObject.Properties.Name -contains "list") -or -not $settings.profiles.list) {
        Ensure-Property $settings.profiles "list" @()
    }

    $tmuxGuids = @($Profiles | ForEach-Object { $_.guid })
    $existing = @($settings.profiles.list)
    $kept = @(
        $existing |
            Where-Object {
                ($tmuxGuids -notcontains $_.guid) -and
                (-not ($_.name -like "tmux-wt*"))
            }
    )

    $settings.profiles.list = @($kept + @($Profiles))
    Write-TerminalSettings $settingsPath $settings

    Write-Output "Installed profiles into Windows Terminal settings:"
    Write-Output $settingsPath
    Write-Output "Backup:"
    Write-Output $backupPath
}

function Install-AppShortcut([string] $ScriptPath) {
    $shortcutDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"
    $shortcutPath = Join-Path $shortcutDir "tmux-wt.lnk"
    $shortcutScript = Install-ShortcutLauncherScript $ScriptPath
    $target = "wscript.exe"
    $arguments = ConvertTo-CommandLineArg $shortcutScript

    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $target
    $shortcut.Arguments = $arguments
    $shortcut.WorkingDirectory = $env:USERPROFILE
    $shortcut.WindowStyle = 1
    $shortcut.Description = "Open tmux sessions in Windows Terminal"
    $iconPath = Get-InstallIconPath
    if (Test-Path $iconPath) {
        $shortcut.IconLocation = "$iconPath,0"
    }
    $shortcut.Save()

    Write-Output "Installed Start Menu shortcut:"
    Write-Output $shortcutPath
}

function Remove-StaleProfileFragment {
    $fragmentPath = Join-Path $env:LOCALAPPDATA "Microsoft\Windows Terminal\Fragments\tmux-wt\tmux-wt.json"
    if (Test-Path $fragmentPath) {
        Remove-Item -Path $fragmentPath -Force
    }
}

if ($InstallProfiles) {
    Install-TerminalProfiles
    exit 0
}

if ($ListDistros) {
    Get-InstalledDistros
    exit 0
}

if ($Refresh) {
    Start-RefreshSessions
}

if ($ChooseNewSession) {
    Start-DistroChooserForNewSession
}

if ($NewSession -or $PrintNewSession) {
    Start-NewTmuxSession
}

if ($AttachSession) {
    Start-AttachTmuxSession
}

$wt = Find-WindowsTerminal
$installedDistros = @(
    Get-InstalledDistros
)
if ($installedDistros.Count -eq 0) {
    Open-Guidance "No WSL distros are installed" @(
        "tmux-wt needs at least one WSL distro with tmux installed.",
        "",
        "Install WSL and a distro:",
        "",
        "wsl --install",
        "",
        "Then install tmux inside the distro:",
        "",
        "wsl -d <distro> -- sudo apt update",
        "wsl -d <distro> -- sudo apt install tmux"
    )
}

$distros = @(
    if ($Distro -and $Distro.Count -gt 0) {
        $Distro
    } else {
        Get-RunningDistros
    }
)
if ($distros.Count -eq 0) {
    if (-not $Print) {
        Show-DistroChooserWindowForNewSession
    }

    Open-Guidance "No running WSL distros" @(
        "tmux-wt found installed WSL distro(s), but none are currently running.",
        "",
        "Create one manually:",
        "",
        "wsl -d $($installedDistros[0]) -- tmux"
    )
}

$tabs = New-Object "System.Collections.Generic.List[string]"
$found = 0

foreach ($d in $distros) {
    $sessions = Get-TmuxSessions $d
    foreach ($session in $sessions) {
        Add-TabArgs $tabs $d $session
        $found++
    }
}

if ($found -eq 0) {
    if (-not $Print) {
        Show-DistroChooserWindowForNewSession
    }

    Open-Guidance "No running tmux sessions" @(
        "tmux-wt found running WSL distro(s), but no running tmux sessions.",
        "",
        "Create one manually:",
        "",
        "wsl -d $($distros[0]) -- tmux"
    )
}

if ($Print) {
    $parts = @((Quote-NativeArg $wt)) + @($tabs | ForEach-Object { Quote-NativeArg $_ })
    Write-Output ($parts -join " ")
    exit 0
}

& $wt @tabs
