# tmux-wt

`tmux-wt` is a lightweight Windows Terminal wrapper for tmux sessions running in
WSL. It opens every running tmux session in every running WSL distro as a
Windows Terminal tab.

Windows Terminal remains the terminal host. tmux remains the multiplexer. tmux
handles panes, pane borders, mouse selection, copy mode, status/window lists,
and key bindings.

## Repository Layout

```text
tmux-wt/
  src/
    tmux-wt.ps1          # main launcher and Windows Terminal profile installer
  scripts/
    install.ps1          # manual installer
    uninstall.ps1        # manual uninstaller
  bin/
    tmux-wt.cmd          # repo-local compatibility shim
  assets/
    tmux.ico             # installed shortcut/profile icon
    tmux-logo.svg        # upstream tmux logo source
    README.md
  config/
    tmux-wrapper.conf    # optional tmux mouse/status config
  LICENSE
```

## Requirements

- Windows
- Windows Terminal
- WSL
- At least one WSL distro
- `tmux` installed inside the WSL distro(s) you want to use
- Windows PowerShell 5.1

No Node, Python, .NET SDK, or build step is required.

## Install

Clone the repo, then run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1
```

The installer:

- copies the launcher to `%LOCALAPPDATA%\tmux-wt\tmux-wt.ps1`
- copies the icon to `%LOCALAPPDATA%\tmux-wt\tmux.ico`
- creates a hidden `wscript.exe` launcher
- creates a Start Menu shortcut named `tmux-wt`
- adds `tmux-wt:*` profiles to Windows Terminal
- leaves your normal Windows Terminal default profile and theme unchanged

## Uninstall

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\uninstall.ps1
```

The uninstaller removes `tmux-wt:*` profiles, the Start Menu shortcut, and the
installed `%LOCALAPPDATA%\tmux-wt` directory. It backs up Windows Terminal
settings before editing.

## Test

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\test.ps1
```

The test script parse-checks PowerShell files, verifies required repo files,
and exercises basic launcher commands.

## Behavior

Launching `tmux-wt`:

- scans all running WSL distros
- finds running tmux sessions in those distros
- opens each session as a Windows Terminal tab

Dropdown entries:

- `tmux-wt: refresh sessions`
- `tmux-wt: <distro>/new session` for every installed WSL distro

`tmux-wt: refresh sessions` scans live and opens tabs for detached tmux
sessions across running WSL distros.

Closing tabs/windows only detaches from tmux. tmux sessions stay alive. If a
tmux session is killed from tmux or another shell, the attached process exits
and the tab closes because `tmux-wt:*` profiles use `"closeOnExit": "always"`.

## Empty States

If `tmux-wt` cannot open tmux tabs, it opens a PowerShell guidance window rather
than disappearing:

- no WSL available
- no WSL distros installed
- no WSL distros running
- no running tmux sessions
- tmux missing from a target distro

When no tmux sessions can be opened but WSL distro(s) are installed, `tmux-wt`
opens a small chooser listing every installed distro. Running distros are marked
`up`; stopped distros are marked `off` and are started when selected. Use
Up/Down and Enter to choose, or Esc to quit. The selected session opens in the
same Windows Terminal tab as the chooser. Other guidance windows print the
situation and concrete next commands.

## Optional tmux Config

For tmux 2.1 and newer:

```tmux
set -g mouse on
```

Optional status/window-list styling:

```tmux
source-file /path/to/tmux-wt/config/tmux-wrapper.conf
```

## Notes

Windows Terminal does not expose a stable plugin API for replacing its tab
model or a per-app profile dropdown. This project intentionally uses the stable
Windows Terminal command-line/profile surface instead.

Known limitations:

- The bare `+` button uses Windows Terminal's global default profile, not a
  tmux-wt-specific default.
- The dropdown profile list is global Windows Terminal state.
- `tmux-wt: refresh sessions` is the live recovery action for detached tmux
  sessions.
- This is a wrapper, not a native Windows Terminal plugin.

## Troubleshooting

- **No window opens:** run `src\tmux-wt.ps1` directly from PowerShell to see the
  guidance output.
- **No sessions appear:** start WSL and create a tmux session with `tmux`.
- **New-session profile fails:** install tmux inside that distro.
- **Dropdown is stale:** rerun `scripts\install.ps1`.
- **Icon looks stale:** restart Explorer or unpin/repin the Start Menu entry.

## License

The wrapper code is MIT-licensed. The bundled tmux logo assets are derived from
the upstream tmux logo, which is ISC-licensed; see [assets/README.md](assets/README.md).
