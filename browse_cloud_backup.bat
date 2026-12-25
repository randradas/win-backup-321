@echo off
setlocal EnableExtensions DisableDelayedExpansion
:: ============================================================================
:: BROWSE DECRYPTED GOOGLE DRIVE BACKUP IN YOUR WEB BROWSER
:: ============================================================================
:: Double-click this file to open a local web view (http://127.0.0.1:<port>)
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

"%RCLONE%" version >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] rclone.exe was not found in PATH or WinGet packages.
    pause
    exit /b 1
)

:: Find an available local port (avoids conflicts with services on port 8080)
set "PORT="
for /f %%p in ('powershell -NoProfile -NonInteractive -Command "$p=$null; foreach($n in 8180..8199){ try{$l=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,$n);$l.Start();$l.Stop();$p=$n;break}catch{} }; if(-not $p){$l=[Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0);$l.Start();$p=$l.LocalEndpoint.Port;$l.Stop()}; $p"') do set "PORT=%%p"
if not defined PORT set "PORT=8180"

set "URL=http://127.0.0.1:%PORT%"

echo Starting local decrypted Google Drive viewer at %URL% ...
echo The browser tab will open automatically once rclone is ready.
echo (Keep this window open while browsing; close it when finished.)
echo.

:: Wait in the background until rclone is listening on %PORT%, then open the URL
start "" /min powershell -NoProfile -NonInteractive -WindowStyle Hidden -Command "$u='%URL%'; for($i=0;$i -lt 120;$i++){ try{$c=[Net.Sockets.TcpClient]::new(); $ar=$c.BeginConnect('127.0.0.1',%PORT%,$null,$null); if($ar.AsyncWaitHandle.WaitOne(200) -and $c.Connected){$c.Close(); Start-Process $u; break}; $c.Close()}catch{}; Start-Sleep -Milliseconds 250 }"

"%RCLONE%" serve http gdrive_crypt: --addr 127.0.0.1:%PORT% --read-only
set "SERVE_EXIT=%ERRORLEVEL%"

if %SERVE_EXIT% NEQ 0 (
    echo.
    echo [ERROR] rclone serve http exited with code %SERVE_EXIT%.
    pause
    exit /b %SERVE_EXIT%
)
