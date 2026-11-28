@echo off
rem dlplaylist -- CMD wrapper for the PowerShell function of the same name (see yt-dlp.ps1)
setlocal
set "YTDLP_PS=powershell.exe"
where pwsh.exe >nul 2>&1 && set "YTDLP_PS=pwsh.exe"
"%YTDLP_PS%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0yt-dlp-run.ps1" dlplaylist %*
exit /b %ERRORLEVEL%
