# win-backup-321

Unified **3-2-1 Windows backup system** combining local disk/folder mirroring (`Robocopy /MIR`) and zero-knowledge client-side encrypted Google Drive backups (`rclone crypt`) in a single script (`backup.bat`), complete with point-in-time archive versioning, offline file catalogs, and physical drive-swap safeguards.

---

## Key Features

* **Single Unified Script (`backup.bat <SOURCE> <DESTINATION>`):**
  * Automatically detects whether `<DESTINATION>` is a local path (`D:\`, `"D:\Backups\Docs"`) or an encrypted cloud remote (`gdrive_crypt:Current`, `"gdrive_crypt:Docs"`).
  * **Never assumes a default source**—both `<SOURCE>` and `<DESTINATION>` are strictly required on every run.
  * **Blocks unencrypted cloud uploads:** any attempt to pass an unencrypted `gdrive:` target is rejected immediately.
* **Canary Safety Markers (Drive-Swap Protection):**
  * Requires `.source_drive` inside `<SOURCE>` (both modes) and `.backup_target` inside `<DESTINATION>` (local mode).
  * Prevents `Robocopy /MIR` or `rclone sync` from wiping data if a drive is disconnected or Windows reassigns drive letters.
* **Zero-Knowledge Cloud Encryption & Time-Machine Versioning:**
  * Uses `rclone crypt` (`AES-256` / `XChaCha20-Poly1305`) to encrypt file contents, file names, and directory names before leaving your PC.
  * Everything in Google Drive lives inside a single root folder (`PC_Backup_Encrypted`): active files in `Current/` and deleted/modified files moved automatically via `--backup-dir` into `Archive/YYYY-MM-DD_HHMM/`.
* **Automatic Offline Cloud Catalog (`cloud_inventory.txt` & `.csv`):**
  * After each cloud run, generates UTF-8 catalogs of all decrypted paths, sizes, and modification timestamps across `Current/` and `Archive/` for instant offline search (`Ctrl+F`, `findstr`, or Excel) with zero API calls.
* **Portable & Zero Hardcoded Paths:**
  * Dynamically resolves its own working directory (`%~dp0`) and locates `rclone.exe` automatically via `PATH` or `%LOCALAPPDATA%\Microsoft\WinGet\Packages`.

---

## Repository Contents

| File | Description |
| :--- | :--- |
| [`backup.bat`](backup.bat) | Main unified backup script (`backup.bat <SOURCE> <DESTINATION>`). |
| [`browse_cloud_backup.bat`](browse_cloud_backup.bat) | Launches a local read-only web UI (`http://127.0.0.1:8080`) to browse and download decrypted files from Google Drive in your browser. |
| [`BACKUP_OPERATIONAL_MANUAL.md`](BACKUP_OPERATIONAL_MANUAL.md) | Complete step-by-step operational & disaster-recovery manual (Markdown). |
| [`BACKUP_OPERATIONAL_MANUAL.pdf`](BACKUP_OPERATIONAL_MANUAL.pdf) | Complete step-by-step operational & disaster-recovery manual (PDF). |
| [`.gitignore`](.gitignore) | Excludes logs (`BackupLog.txt`, `BackupCloudLog.txt`), personal file inventories (`cloud_inventory.*`), and `rclone.conf`. |

---

## Quick Start

### 1. Create Drive / Folder Safety Markers
```cmd
:: On the source drive or folder
type nul > E:\.source_drive

:: On the local destination drive or folder
type nul > D:\.backup_target
```

### 2. Run Backups Manually
```cmd
:: Local drive mirror (requires Administrator privileges for Robocopy /B)
backup.bat E:\ D:\

:: Local folder backup (requires Administrator privileges)
backup.bat "C:\My Documents" "D:\Backups\Documents"

:: Encrypted cloud drive backup to Google Drive (PC_Backup_Encrypted/Current)
backup.bat E:\ gdrive_crypt:Current

:: Encrypted cloud folder backup to Google Drive (PC_Backup_Encrypted/Documents/Current)
backup.bat "C:\My Documents" "gdrive_crypt:Documents"
```

### 3. Automate with Windows Task Scheduler
See **Section 5 (Step 4)** of [`BACKUP_OPERATIONAL_MANUAL.md`](BACKUP_OPERATIONAL_MANUAL.md) for the exact PowerShell commands to register:
1. **`Local Hard Drive Backup`** — Daily at **11:30 PM** (`RunLevel: Highest`), running `backup.bat E:\ D:\`.
2. **`Cloud Encrypted Backup`** — Daily at **12:00 AM**, running `backup.bat E:\ gdrive_crypt:Current`.

---

## Full Documentation & Disaster Recovery

For complete instructions on setting up Google Cloud OAuth with `scope = drive.file` (compatible with **Google Advanced Protection Program**), configuring `rclone crypt`, restoring files via CLI or browser, and rebuilding the system from scratch on a new PC, read [`BACKUP_OPERATIONAL_MANUAL.md`](BACKUP_OPERATIONAL_MANUAL.md) or [`BACKUP_OPERATIONAL_MANUAL.pdf`](BACKUP_OPERATIONAL_MANUAL.pdf).
