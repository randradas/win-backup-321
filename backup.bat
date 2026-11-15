@echo off
setlocal EnableExtensions DisableDelayedExpansion
:: ============================================================================
:: UNIFIED BACKUP SCRIPT (LOCAL ROBOCOPY MIRROR & ENCRYPTED GOOGLE DRIVE)
:: ============================================================================
:: Usage (ALWAYS requires 2 parameters - never assumes a default source):
::   backup.bat <ORIGEN> <DESTINO>
::
:: Examples:
::   1. Local Drive Mirror  : backup.bat E:\ D:\
::   2. Local Folder Backup : backup.bat "C:\Mis Documentos" "D:\Backups\Documentos"
::   3. Cloud Drive Backup  : backup.bat E:\ gdrive_crypt:Current
::   4. Cloud Folder Backup : backup.bat "C:\Mis Documentos" "gdrive_crypt:Documentos"
::
:: Automatic Mode Detection:
::   - If <DESTINO> starts with "gdrive_crypt:", the script runs in
::     ENCRYPTED CLOUD MODE (rclone sync + Archive versioning + inventory).
::   - Unencrypted "gdrive:" is blocked so no file is ever uploaded unencrypted.
::   - Otherwise, the script runs in LOCAL MODE (Robocopy /MIR, requires Admin).
::
:: Google Drive Root Directory Structure:
::   - "gdrive_crypt:" points to the single root folder "PC_Backup_Encrypted"
::     in Google Drive (gdrive:PC_Backup_Encrypted).
::   - Both "Current" (active files) and "Archive/YYYY-MM-DD_HHMM" (deleted or
::     modified files) live INSIDE that same root directory ? nothing is ever
::     placed outside the backup root directory in Google Drive.
::
:: Mandatory Safety Markers (Protects against swapped drive letters / wrong paths):
::   - Every <ORIGEN> must contain      : .source_drive
::       Create with: type nul > "<ORIGEN>\.source_drive"
::   - Every local <DESTINO> must contain: .backup_target
::       Create with: type nul > "<DESTINO>\.backup_target"
::
:: Scheduled Tasks (Windows Task Scheduler):
::   - "Local Hard Drive Backup" (Daily 23:30, Admin) : backup.bat E:\ D:\
::   - "Cloud Encrypted Backup"  (Daily 00:00, User)  : backup.bat E:\ gdrive_crypt:Current
:: ============================================================================

:: Resolve script directory dynamically (no hardcoded user paths)
set "BACKUP_DIR=%~dp0"
if "%BACKUP_DIR:~-1%/"=="\/" set "BACKUP_DIR=%BACKUP_DIR:~0,-1%"
set "LOCAL_LOG=%BACKUP_DIR%\BackupLog.txt"
set "CLOUD_LOG=%BACKUP_DIR%\BackupCloudLog.txt"

:: Resolve rclone.exe dynamically from PATH or WinGet packages
set "RCLONE=rclone"
where rclone >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    for /f "delims=" %%p in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\rclone.exe" 2^>nul') do set "RCLONE=%%p"
)

:: ----------------------------------------------------------------------------
:: 1. Validate Arguments (Strictly requires BOTH <ORIGEN> and <DESTINO>)
:: ----------------------------------------------------------------------------
if "%~1"=="" (
    echo [ERROR] Missing source and destination arguments.
    echo Usage: backup.bat ^<ORIGEN^> ^<DESTINO^>
    echo   Local example : backup.bat E:\ D:\
    echo   Cloud example : backup.bat E:\ gdrive_crypt:Current
    timeout /t 30
    exit /b 1
)
if "%~2"=="" (
    echo [ERROR] Missing destination argument. Both ^<ORIGEN^> and ^<DESTINO^> are required.
    echo Usage: backup.bat ^<ORIGEN^> ^<DESTINO^>
    echo   Local example : backup.bat E:\ D:\
    echo   Cloud example : backup.bat E:\ gdrive_crypt:Current
    timeout /t 30
    exit /b 1
)

set "RAW_SRC=%~1"
set "RAW_DST=%~2"

:: Normalize local source path (strip trailing backslash so E:\ becomes E: and C:\Dir\ becomes C:\Dir)
set "SRC_NO_SLASH=%RAW_SRC%"
if "%SRC_NO_SLASH:~-1%"=="\" set "SRC_NO_SLASH=%SRC_NO_SLASH:~0,-1%"

:: Format source argument safely for robocopy & rclone:
:: Drive roots (E:) must be passed as E:\ without quotes; subfolders are passed quoted without trailing "\"
set "SRC_CMD="%SRC_NO_SLASH%""
if "%SRC_NO_SLASH:~1,1%"==":" if "%SRC_NO_SLASH:~2,1%"=="" set "SRC_CMD=%SRC_NO_SLASH%\"

:: ----------------------------------------------------------------------------
:: 2. Verify Source Exists & Has Safety Marker (.source_drive)
:: ----------------------------------------------------------------------------
if not exist "%SRC_NO_SLASH%\" (
    echo [ERROR] Source folder or drive "%SRC_NO_SLASH%\" does not exist or is disconnected!
    timeout /t 30
    exit /b 1
)

if not exist "%SRC_NO_SLASH%\.source_drive" (
    echo [ERROR] Source safety marker "%SRC_NO_SLASH%\.source_drive" not found!
    echo Verify the source path is correct and has not swapped drive letters.
    echo To authorize this folder as a backup source, run:
    echo   type nul ^> "%SRC_NO_SLASH%\.source_drive"
    timeout /t 30
    exit /b 1
)

:: ----------------------------------------------------------------------------
:: 3. Auto-Detect Mode from <DESTINO>: CLOUD (gdrive_crypt:) vs LOCAL
:: ----------------------------------------------------------------------------
if /I "%RAW_DST:~0,7%"=="gdrive:" (
    echo [ERROR] Unencrypted Google Drive destination ^("%RAW_DST%"^) is not allowed!
    echo Always use "gdrive_crypt:" ^(e.g. "gdrive_crypt:Current"^) so all cloud backups are encrypted.
    timeout /t 30
    exit /b 1
)
if /I "%RAW_DST:~0,13%"=="gdrive_crypt:" goto :cloud_mode
goto :local_mode

:: ============================================================================
:: MODE A: LOCAL ROBOCOPY MIRROR
:: ============================================================================
:local_mode
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo [ERROR] Local backup mode requires Administrator privileges for /B ^(Backup Mode^).
    echo Right-click backup.bat and select "Run as administrator" ^(or run from an Admin terminal^).
    timeout /t 30
    exit /b 1
)

set "DST_NO_SLASH=%RAW_DST%"
if "%DST_NO_SLASH:~-1%"=="\" set "DST_NO_SLASH=%DST_NO_SLASH:~0,-1%"

if /I "%SRC_NO_SLASH%"=="%DST_NO_SLASH%" (
    echo [ERROR] Source and destination paths cannot be the same ^("%SRC_NO_SLASH%"^)!
    timeout /t 30
    exit /b 1
)

set "DST_CMD="%DST_NO_SLASH%""
set "EXTRA_ATTR="
if "%DST_NO_SLASH:~1,1%"==":" if "%DST_NO_SLASH:~2,1%"=="" (
    set "DST_CMD=%DST_NO_SLASH%\"
) else (
    :: Prevent Robocopy from applying root drive System+Hidden attributes to a destination subfolder
    set "EXTRA_ATTR=/A-:SH"
)

if not exist "%DST_NO_SLASH%\" (
    echo [ERROR] Destination folder or drive "%DST_NO_SLASH%\" does not exist!
    echo Create the folder first and add its safety marker:
    echo   mkdir "%DST_NO_SLASH%"
    echo   type nul ^> "%DST_NO_SLASH%\.backup_target"
    timeout /t 30
    exit /b 1
)

if not exist "%DST_NO_SLASH%\.backup_target" (
    echo [ERROR] Destination safety marker "%DST_NO_SLASH%\.backup_target" not found!
    echo Verify the destination is the intended backup target.
    echo To authorize this folder as a backup destination, run:
    echo   type nul ^> "%DST_NO_SLASH%\.backup_target"
    timeout /t 30
    exit /b 1
)

echo ============================================================================
echo [LOCAL BACKUP] %SRC_NO_SLASH%\ -^> %DST_NO_SLASH%\
echo Log file: %LOCAL_LOG%
echo ============================================================================

robocopy %SRC_CMD% %DST_CMD% /MIR /B /J /DCOPY:DAT /XJ %EXTRA_ATTR% /XD "$RECYCLE.BIN" "System Volume Information" /XF ".source_drive" ".backup_target" /R:3 /W:5 /NP /MT:4 /TEE /LOG+:"%LOCAL_LOG%"

if %ERRORLEVEL% GEQ 8 (
    echo.
    echo [WARNING] Robocopy reported errors ^(Exit Code: %ERRORLEVEL%^). Check %LOCAL_LOG%.
    timeout /t 30
    exit /b %ERRORLEVEL%
)

echo.
echo [OK] Local backup completed successfully!
exit /b 0

:: ============================================================================
:: MODE B: ENCRYPTED CLOUD BACKUP (GOOGLE DRIVE VIA RCLONE)
:: ============================================================================
:cloud_mode
:: Split <REMOTE>:<SUBPATH>
set "REMOTE_NAME="
set "REMOTE_SUBPATH="
for /f "tokens=1* delims=:" %%r in ("%RAW_DST%") do (
    set "REMOTE_NAME=%%r"
    set "REMOTE_SUBPATH=%%s"
)

:: Trim leading/trailing slashes from REMOTE_SUBPATH
if "%REMOTE_SUBPATH%"=="" goto :after_trim
if "%REMOTE_SUBPATH:~0,1%"=="/" set "REMOTE_SUBPATH=%REMOTE_SUBPATH:~1%"
if "%REMOTE_SUBPATH%"=="" goto :after_trim
if "%REMOTE_SUBPATH:~0,1%/"=="\/" set "REMOTE_SUBPATH=%REMOTE_SUBPATH:~1%"
if "%REMOTE_SUBPATH%"=="" goto :after_trim
if "%REMOTE_SUBPATH:~-1%"=="/" set "REMOTE_SUBPATH=%REMOTE_SUBPATH:~0,-1%"
if "%REMOTE_SUBPATH%"=="" goto :after_trim
if "%REMOTE_SUBPATH:~-1%/"=="\/" set "REMOTE_SUBPATH=%REMOTE_SUBPATH:~0,-1%"
:after_trim

"%RCLONE%" listremotes | findstr /I /B /C:"%REMOTE_NAME%:" >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [ERROR] Remote "%REMOTE_NAME%:" is not configured in rclone!
    echo See Section 5 of BACKUP_OPERATIONAL_MANUAL.pdf to configure rclone.
    timeout /t 30
    exit /b 1
)

for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd_HHmm"') do set "DATESTAMP=%%i"

:: ----------------------------------------------------------------------------
:: Resolve SYNC_TARGET and ARCHIVE_DIR so EVERYTHING stays inside the single
:: root folder "PC_Backup_Encrypted" on Google Drive (gdrive_crypt:):
:: ----------------------------------------------------------------------------
if "%REMOTE_SUBPATH%"=="" set "REMOTE_SUBPATH=Current"
set "IS_ARCHIVE=0"
if /I "%REMOTE_SUBPATH%"=="Archive" set "IS_ARCHIVE=1"
if /I "%REMOTE_SUBPATH:~0,8%"=="Archive/" set "IS_ARCHIVE=1"
if /I "%REMOTE_SUBPATH:~0,8%/"=="Archive\/" set "IS_ARCHIVE=1"
if "%IS_ARCHIVE%"=="1" (
    echo [ERROR] Destination cannot be "%RAW_DST%" because "Archive" is reserved for version history!
    echo Use "gdrive_crypt:Current" or another folder name ^(e.g. "gdrive_crypt:MisDatos"^).
    timeout /t 30
    exit /b 1
)
set "DRIVE_ROOT_INFO=gdrive:PC_Backup_Encrypted (encrypted via gdrive_crypt:)"
if /I "%REMOTE_SUBPATH%"=="Current" (
    set "SYNC_TARGET=gdrive_crypt:Current"
    set "ARCHIVE_DIR=gdrive_crypt:Archive/%DATESTAMP%"
) else (
    set "DRIVE_ROOT_INFO=gdrive_crypt:%REMOTE_SUBPATH% (inside PC_Backup_Encrypted)"
    set "SYNC_TARGET=gdrive_crypt:%REMOTE_SUBPATH%/Current"
    set "ARCHIVE_DIR=gdrive_crypt:%REMOTE_SUBPATH%/Archive/%DATESTAMP%"
)

echo ============================================================================
echo [CLOUD BACKUP] %SRC_NO_SLASH%\ -^> %SYNC_TARGET%
echo Drive Root  : %DRIVE_ROOT_INFO%
echo Archive Dir : %ARCHIVE_DIR% ^(inside %DRIVE_ROOT_INFO%^)
echo Log file    : %CLOUD_LOG%
echo ============================================================================

echo. >> "%CLOUD_LOG%"
echo ============================================================================ >> "%CLOUD_LOG%"
echo [RUN STARTED] %DATESTAMP% ^| Source: %SRC_NO_SLASH%\ -^> %SYNC_TARGET% (Archive: %ARCHIVE_DIR% inside %DRIVE_ROOT_INFO%) >> "%CLOUD_LOG%"
echo ============================================================================ >> "%CLOUD_LOG%"

"%RCLONE%" sync %SRC_CMD% "%SYNC_TARGET%" ^
    --backup-dir "%ARCHIVE_DIR%" ^
    --exclude "/$RECYCLE.BIN/**" ^
    --exclude "/System Volume Information/**" ^
    --exclude "/.source_drive" ^
    --exclude "/.backup_target" ^
    --drive-chunk-size 64M ^
    --drive-stop-on-upload-limit ^
    --transfers 4 ^
    --checkers 8 ^
    --fast-list ^
    --retries 3 ^
    --low-level-retries 10 ^
    --stats 1m ^
    --stats-one-line ^
    --log-file="%CLOUD_LOG%" ^
    --log-level INFO ^
    --progress

set "SYNC_EXIT=%ERRORLEVEL%"

:: Update local Cloud Backup Inventories (.txt and .csv) when using gdrive_crypt:
if /I "%REMOTE_NAME%"=="gdrive_crypt" (
    echo.
    echo Updating local cloud inventory files ^(cloud_inventory.txt ^& cloud_inventory.csv^)...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; $q = [string][char]34; $raw = & '%RCLONE%' lsf gdrive_crypt: -R --files-only --format 'tsp' --separator ' | ' --fast-list; $utf8Bom = New-Object System.Text.UTF8Encoding($true); [System.IO.File]::WriteAllLines('%BACKUP_DIR%\cloud_inventory.txt', (@('ModifiedTime | SizeBytes | CloudPath') + $raw), $utf8Bom); $csv = New-Object System.Collections.Generic.List[string]($raw.Count + 1); $csv.Add('CloudPath,SizeBytes,ModifiedTime'); foreach ($line in $raw) { $p = $line.Split(@(' | '), 3, [System.StringSplitOptions]::None); if ($p.Length -eq 3) { $csv.Add($q + $p[2].Replace($q, $q + $q) + $q + ',' + $p[1] + ',' + $p[0]) } }; [System.IO.File]::WriteAllLines('%BACKUP_DIR%\cloud_inventory.csv', $csv, $utf8Bom)"
)

echo [RUN FINISHED] %DATESTAMP% ^| Exit Code: %SYNC_EXIT% >> "%CLOUD_LOG%"
echo ============================================================================ >> "%CLOUD_LOG%"

if %SYNC_EXIT% NEQ 0 (
    echo.
    echo [WARNING] rclone reported an issue ^(Exit Code: %SYNC_EXIT%^). Check %CLOUD_LOG%.
    timeout /t 30
    exit /b %SYNC_EXIT%
)

echo.
echo [OK] Encrypted cloud backup completed successfully!
exit /b 0
