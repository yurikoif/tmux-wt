# Changelog

## 0.2.0 - 2026-05-31

- Added an interactive empty-state distro chooser when no tmux sessions can be
  opened.
- Lists all installed WSL distros and marks each one as `up` or `off`.
- Starts stopped distros when selected and creates the first tmux session there.
- Keeps the chooser and newly-created tmux session in the same Windows Terminal
  tab.
- Handles `tmux list-sessions` no-server states without crashing.
- Expanded tests with mocked WSL states for no installed distros, no running
  distros, no tmux sessions, and active tmux sessions.

## 0.1.0 - 2026-05-31

- Initial manual-install release.
- Added Windows Terminal wrapper for tmux sessions running in WSL.
- Opens all running tmux sessions across running WSL distros as tabs.
- Added `tmux-wt: refresh sessions` dropdown profile.
- Added per-distro `tmux-wt: <distro>/new session` dropdown profiles.
- Added Start Menu shortcut with hidden launcher and tmux icon.
- Added installer, uninstaller, test script, README, and license.
- Added guidance windows for missing WSL, missing distros, no running distros,
  no running tmux sessions, and missing tmux.
