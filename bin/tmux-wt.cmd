@echo off
setlocal
pushd "%~dp0.." >nul || exit /b 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%CD%\src\tmux-wt.ps1" %*
set "tmux_wt_exit=%ERRORLEVEL%"
popd >nul
exit /b %tmux_wt_exit%
