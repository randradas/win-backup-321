@echo off
setlocal EnableExtensions DisableDelayedExpansion
:: ============================================================================
:: BROWSE DECRYPTED GOOGLE DRIVE BACKUP IN YOUR WEB BROWSER
:: ============================================================================
:: Double-click this file to open a local web view (http://127.0.0.1:8080)
:: of your encrypted Google Drive backup with normal, decrypted folder and
:: file names. Click any file in your browser to download/restore it!
:: Close this window when you are done browsing.
:: ============================================================================

:: Resolve rclone.exe dynamically from PATH or WinGet packages
set "RCLONE=rclone"
where rclone >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    for /f "delims=" %%p in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\rclone.exe" 2^>nul') do set "RCLONE=%%p"
)

echo Opening http://127.0.0.1:8080 in your default browser...
echo (Keep this window open while browsing; close it when finished.)
echo.
start "" "http://127.0.0.1:8080"
"%RCLONE%" serve http gdrive_crypt: --addr 127.0.0.1:8080 --read-only
