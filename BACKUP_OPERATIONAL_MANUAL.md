# PC Backup System — Complete Operational & Disaster Recovery Manual

**Last Updated:** November 2026  
**Location of Scripts & Logs:** `<BACKUP_DIR>\` *(e.g. `C:\path\to\backup\`)*  
**Credentials & Secrets Vault:** Stored in Password Manager under entry **`"PC Backup"`**

---

## 1. Architecture & Unified Single-Script Overview

This system implements a hardened **3-2-1 Backup Strategy** protecting the primary data drive (`E:\`, 2 TB HDD, ~1.4 TB used) across two independent layers using a **single unified script** (`backup.bat <ORIGEN> <DESTINO>`) that always requires both source and destination parameters and automatically detects whether the destination is local or in Google Drive:

| Layer | Command Executed | Tool & Mode | Schedule | What It Protects Against |
| :--- | :--- | :--- | :--- | :--- |
| **Tier 1: Local Mirror** | `backup.bat E:\ D:\` | `robocopy /MIR`<br>*(Auto-detected Local Mode)* | **Daily at 11:30 PM**<br>*(Task Scheduler: `Local Hard Drive Backup`)* | Instant local recovery (0 download wait) if `E:\` suffers a mechanical/hardware failure. |
| **Tier 2: Encrypted Cloud + Time Machine** | `backup.bat E:\ gdrive_crypt:Current` | `rclone sync` + `crypt`<br>*(Auto-detected Cloud Mode)* | **Daily at 12:00 AM**<br>*(Task Scheduler: `Cloud Encrypted Backup`)* | Accidental deletions, file corruption, ransomware, theft, fire, or dual local disk failure. |

### Key Rules of `backup.bat <ORIGEN> <DESTINO>`
1. **Both Parameters Are Always Mandatory (`<ORIGEN>` and `<DESTINO>`):**
   * The script **never assumes a default source**. If either `<ORIGEN>` or `<DESTINO>` is omitted, `backup.bat` aborts immediately with an error.
2. **Zero Hardcoded Paths:**
   * `backup.bat` and `browse_cloud_backup.bat` automatically resolve their own folder (`%~dp0`) and dynamically locate `rclone.exe` via `PATH` or `%LOCALAPPDATA%\Microsoft\WinGet\Packages`. You can move the backup folder to any path or PC without editing the scripts.
3. **Automatic Mode Detection from `<DESTINO>`:**
   * If `<DESTINO>` starts with `gdrive_crypt:`, `backup.bat` runs in **Encrypted Cloud Mode** (`rclone sync` + `Archive` versioning + inventory update). Unencrypted `gdrive:` destinations are strictly blocked so no file can ever be uploaded without encryption.
   * Otherwise, `backup.bat` runs in **Local Mode** (`robocopy /MIR`, requiring Administrator privileges).
4. **Single Root Directory in Google Drive (`PC_Backup_Encrypted`):**
   * In the root of your Google Drive (*"Mi unidad"*), there is **only one folder**: **`PC_Backup_Encrypted`**.
   * Because `gdrive_crypt:` is mapped in `rclone.conf` to `gdrive:PC_Backup_Encrypted`, everything accessed via `gdrive_crypt:` lives **inside** `PC_Backup_Encrypted`:
     * `gdrive_crypt:Current` → `gdrive:PC_Backup_Encrypted/Current` *(encrypted active mirror)*
     * `gdrive_crypt:Archive/YYYY-MM-DD_HHMM` → `gdrive:PC_Backup_Encrypted/Archive/YYYY-MM-DD_HHMM` *(encrypted version history)*
   * Nothing (including `Archive`) is ever placed separately at the root of Google Drive. If you back up another folder to a custom cloud destination (`backup.bat "C:\Documentos" gdrive_crypt:Documentos`), the script places both `Current` and `Archive` inside that destination (`gdrive_crypt:Documentos/Current` and `gdrive_crypt:Documentos/Archive/YYYY-MM-DD_HHMM`).
5. **Mandatory Safety Markers (Always Enforced):**
   * Every `<ORIGEN>` directory or drive must contain `.source_drive`:
     ```cmd
     type nul > "<ORIGEN>\.source_drive"
     ```
   * Every local `<DESTINO>` directory or drive must contain `.backup_target`:
     ```cmd
     type nul > "<DESTINO>\.backup_target"
     ```
   * If a drive is unplugged or Windows swaps drive letters, `backup.bat` aborts immediately before copying or deleting anything.
6. **Examples (Full Drives or Specific Folders):**
   * **Local drive mirror (run as Administrator):**
     ```cmd
     C:\path\to\backup\backup.bat E:\ D:\
     ```
   * **Local folder backup (run as Administrator):**
     ```cmd
     C:\path\to\backup\backup.bat "C:\Mis Documentos" "D:\Backups\Documentos"
     ```
   * **Cloud drive backup:**
     ```cmd
     C:\path\to\backup\backup.bat E:\ gdrive_crypt:Current
     ```
   * **Cloud folder backup:**
     ```cmd
     C:\path\to\backup\backup.bat "C:\Mis Documentos" "gdrive_crypt:Documentos"
     ```

### How the Nightly Automated Workflow Runs
1. **11:30 PM (`Local Hard Drive Backup`):**
   * Runs `backup.bat E:\ D:\` with Administrator privileges (`RunLevel: Highest`).
   * Verifies that both physical drive safety markers (`E:\.source_drive` and `D:\.backup_target`) exist.
   * Mirrors `E:\` to `D:\` using unbuffered I/O (`/J`) and 4 threads (`/MT:4`), excluding system folders (`$RECYCLE.BIN`, `System Volume Information`) and the two marker files.
   * Appends detailed run statistics to `BackupLog.txt` (in the same folder as `backup.bat`).
2. **12:00 AM (`Cloud Encrypted Backup`):**
   * Runs `backup.bat E:\ gdrive_crypt:Current`.
   * Verifies `E:\.source_drive` and the `gdrive_crypt:` configuration exist.
   * Encrypts all files and folder names on the fly (`AES-256` / `XChaCha20-Poly1305`) and syncs `E:\` to `gdrive_crypt:Current` (inside the single root directory `PC_Backup_Encrypted` on Google Drive).
   * **Deletion & Overwrite Protection (`--backup-dir`):** Any file deleted or modified on `E:\` is **never deleted** from Google Drive. Instead, the old version is automatically moved into `gdrive_crypt:Archive/YYYY-MM-DD_HHMM/` (also located inside `PC_Backup_Encrypted` on Google Drive).
   * **Automatic Cloud Inventory Update:** At the end of every cloud run, `backup.bat` queries `gdrive_crypt:` and updates two local catalog files (`cloud_inventory.txt` and `cloud_inventory.csv`) listing every decrypted file path, size, and timestamp across both `Current/` and `Archive/`.
   * Appends logs to `BackupCloudLog.txt` (in the same folder as `backup.bat`).

---

## 2. Where Secrets Are Stored (`"PC Backup"` in Password Manager)

> **CRITICAL DISASTER RECOVERY REQUIREMENT:**  
> Because `rclone crypt` uses zero-knowledge client-side encryption, **Google cannot decrypt your files** if you lose your password. Furthermore, because your Google account uses **Google Advanced Protection Program** with `scope = drive.file`, only your specific Google OAuth `Client ID` has visibility into the `PC_Backup_Encrypted` folder.

Ensure the **`"PC Backup"`** entry in your Password Manager always contains:
1. **Master Encryption Password** (used when creating `gdrive_crypt`).
2. **Google Cloud OAuth `Client ID`** (ends with `.apps.googleusercontent.com`).
3. **Google Cloud OAuth `Client Secret`**.
4. **Full contents (or file attachment) of `rclone.conf`**, located on Windows at:
   ```text
   %APPDATA%\rclone\rclone.conf
   ```

---

## 3. File & Script Inventory (`C:\path\to\backup\`)

| File | Purpose |
| :--- | :--- |
| **`backup.bat`** | Unified backup script (`backup.bat <ORIGEN> <DESTINO>`). Requires both arguments. Auto-detects Local Mode (`robocopy /MIR`) vs. Encrypted Cloud Mode (`rclone sync` into `PC_Backup_Encrypted` via `gdrive_crypt:` with internal `Archive` versioning and inventory generation). |
| **`browse_cloud_backup.bat`** | Opens a local read-only web server (`http://127.0.0.1:8080`) in your browser showing decrypted folder and file names inside `PC_Backup_Encrypted` for point-and-click downloading. |
| **`cloud_inventory.txt`** | Auto-updated plain-text catalog (`ModifiedTime \| SizeBytes \| CloudPath`) of every file inside `PC_Backup_Encrypted` (`Current/` and `Archive/`) for instant `Ctrl+F` or `findstr` search. |
| **`cloud_inventory.csv`** | Auto-updated CSV catalog (`CloudPath,SizeBytes,ModifiedTime`) for sorting/filtering in Excel. |
| **`BackupLog.txt`** | Historical log file for Local Mode runs (`backup.bat E:\ D:\`). |
| **`BackupCloudLog.txt`** | Historical log file for Cloud Mode runs (`backup.bat E:\ gdrive_crypt:Current`). |
| **`BACKUP_OPERATIONAL_MANUAL.md` / `.pdf`** | Complete operational and step-by-step disaster recovery documentation. |

---

## 4. How to Browse & Recover Files Step by Step

### A. Recovering from the Local Backup (`D:\`)
If `E:\` fails or you need a file immediately:
* Open Windows File Explorer and browse directly to `D:\` (all files are stored unencrypted in their exact folder structure).

### B. Browsing & Downloading via Web Browser (`browse_cloud_backup.bat`)
* Double-click `browse_cloud_backup.bat`.
* Your default browser will open `http://127.0.0.1:8080` showing all folders (`Current/`, `Archive/`) with normal decrypted names. Click any file to download it, and close the terminal window when finished.

### C. Finding Any Cloud File Offline Using `cloud_inventory.txt` / `.csv` (Instant, 0 API Calls)
Because filenames inside `PC_Backup_Encrypted` on the Google Drive website are encrypted, you can also use your local inventory files without even opening `browse_cloud_backup.bat`:

1. **Search in Notepad / VS Code / Excel:**
   Open `cloud_inventory.txt` (or `cloud_inventory.csv` in Excel) and press `Ctrl + F` to find the file name. Each line shows the exact path inside `gdrive_crypt:` (`PC_Backup_Encrypted`) to pass to `rclone copy`:
   ```text
   2014-01-09 23:31:27 | 594919599 | Current/04_Musica_y_Conciertos/Discos_y_BSO/Daft Punk Tron Legacy.mp4
   ```
2. **Search from Command Prompt / PowerShell using `findstr`:**
   ```powershell
   findstr /I "Tron" "C:\path\to\backup\cloud_inventory.txt"
   ```

### D. Querying Google Drive Live via Command Line
If you don't have the local inventory file handy (e.g. on another PC), query `gdrive_crypt:` (which decrypts `gdrive:PC_Backup_Encrypted` on the fly) directly:

1. **List top-level folders in your current backup (`PC_Backup_Encrypted/Current`):**
   ```powershell
   rclone lsd gdrive_crypt:Current
   ```
2. **List all files inside a specific folder (with file sizes):**
   ```powershell
   rclone ls "gdrive_crypt:Current/01_Fotos_y_Recuerdos"
   ```
3. **List all historical `Archive` snapshots (`PC_Backup_Encrypted/Archive`):**
   ```powershell
   rclone lsd gdrive_crypt:Archive
   ```
4. **Search live across all historical `Archive` dates:**
   ```powershell
   rclone lsf -R gdrive_crypt:Archive --include "*filename*"
   ```

### E. Restoring Files or Folders from the Cloud via Command Line
> **Important:** Always use `rclone copy` (never `rclone sync`) when restoring so you don't accidentally overwrite other local files. Copy the path from `cloud_inventory.txt` and prefix it with `gdrive_crypt:`:

1. **Restore an entire folder from the latest backup (`Current`) to a local folder:**
   ```powershell
   rclone copy "gdrive_crypt:Current/01_Fotos_y_Recuerdos" "E:\Restored_Fotos" --progress
   ```
2. **Restore a single file (using the path from `cloud_inventory.txt`):**
   ```powershell
   rclone copy "gdrive_crypt:Current/07_Backups/archivo_ejemplo.zip" "$env:USERPROFILE\Desktop\Restored" --progress
   ```
3. **Restore a deleted/modified file from a specific date in `Archive`:**
   ```powershell
   rclone copy "gdrive_crypt:Archive/2026-11-10_0000/01_Fotos_y_Recuerdos" "$env:USERPROFILE\Desktop\Restored_From_Archive" --progress
   ```

### F. Mounting the Encrypted Backup as a Local Windows Drive Letter (Optional)
If you have `WinFsp` installed (`winget install WinFsp.WinFsp`), you can mount `gdrive_crypt:` (`PC_Backup_Encrypted`) as a real Windows drive letter (`Z:\`) in File Explorer:
```powershell
rclone mount gdrive_crypt: Z: --read-only
```

---

## 5. How to Rebuild Everything from Scratch (Step-by-Step Disaster Recovery)

If you ever buy a new PC, reinstall Windows, or replace hard drives, follow these steps in order to restore the entire backup system from zero without needing any helper wizard scripts.

### Step 1: Prepare the Physical Drives or Folders (`.source_drive` & `.backup_target`)
`backup.bat` refuses to run unless safety marker files exist in `<ORIGEN>` (and in `<DESTINO>` for local backups). This prevents `/MIR` from wiping your backup if Windows swaps drive letters.

Open Command Prompt and create the markers on the respective drives:
```cmd
:: 1. On the Source Data Drive (E:\)
type nul > E:\.source_drive

:: 2. On the Destination Backup Drive (D:\)
type nul > D:\.backup_target
```
*(If you ever want to back up a specific folder, create `.source_drive` inside that source folder and `.backup_target` inside its local destination folder using the same `type nul > ...` command.)*

---

### Step 2: Install `rclone`
Open PowerShell and run:
```powershell
winget install Rclone.Rclone
```
*(Restart your terminal after installation so `rclone` is in your `PATH`, or check its exact executable path with `(Get-Command rclone).Source`.)*

---

### Step 3: Restore `rclone` Configuration (Fastest Method) vs. Fresh Setup from Zero

#### Option A — Fast Restore Using Your `"PC Backup"` Password Manager Entry (Recommended)
1. Open your Password Manager and open the **`"PC Backup"`** entry.
2. Copy your saved `rclone.conf` file to:
   ```text
   %APPDATA%\rclone\rclone.conf
   ```
3. If the OAuth token inside `rclone.conf` needs refreshing on the new PC, run:
   ```powershell
   rclone config reconnect gdrive:
   ```
   *(Or, if you ever need to update the `Client ID` and `Client Secret` on an existing `gdrive` remote and refresh its token in one step, run:)*
   ```powershell
   rclone config update gdrive client_id "YOUR_CLIENT_ID" client_secret "YOUR_CLIENT_SECRET" scope "drive.file" config_refresh_token true
   ```
4. Sign in with your Google account in the browser window that opens. Your encrypted remote (`gdrive_crypt:`) will immediately work without needing to recreate anything in Google Cloud!

---

#### Option B — Recreating Google Cloud OAuth & `rclone` from Scratch (Step by Step)
If you ever lose `rclone.conf` or need to configure `rclone` from zero:

> **Note on Google Advanced Protection Program:**  
> Because your Google account is enrolled in **Google Advanced Protection Program**, Google blocks custom OAuth Client IDs that request the full `drive` scope (`Error 400: policy_enforced`).  
> You **must** use `scope = drive.file`, which Advanced Protection allows. Keep in mind that `drive.file` only grants access to folders created by that specific `Client ID`—so to read existing backups in `PC_Backup_Encrypted`, always reuse the `Client ID` and `Client Secret` saved in your **`"PC Backup"`** Password Manager entry!

1. **Google Cloud Console Setup (`https://console.cloud.google.com`):**
   * Create or select your project (`rclone-backup`).
   * Go to **APIs & Services → Library**, search for **Google Drive API**, and click **Enable**.
   * Go to **Google Auth Platform → Branding**:
     * **App name:** `rclone`
     * **User support email & Developer contact email:** `<YOUR_GOOGLE_EMAIL>`
     * **App domain placeholders** *(required by Google's UI to unlock publishing)*:
       * Application home page: `https://example.com`
       * Application privacy policy link: `https://example.com/privacy`
       * Application Terms of Service link: `https://example.com/tos`
       * Authorised domains: `example.com`
     * Click **Save** at the bottom.
   * Go to **Google Auth Platform → Audience**:
     * Click **Publish app** (moves status from *Testing* to *In production* so tokens don't expire every 7 days).
   * Go to **Google Auth Platform → Clients**:
     * Click **+ Create Client** → Application type: **Desktop app** → Name: `rclone-pc`.
     * Copy the **Client ID** and **Client Secret** and save them in your **`"PC Backup"`** Password Manager entry.

2. **Create the `gdrive` and `gdrive_crypt` Remotes in `rclone`:**
   Open PowerShell and run these two commands (replacing `YOUR_CLIENT_ID`, `YOUR_CLIENT_SECRET`, and `YOUR_MASTER_PASSWORD` with the values from your **`"PC Backup"`** Password Manager entry):
   ```powershell
   # 1. Create the base Google Drive connection using your Client ID, Secret, and drive.file scope:
   rclone config create gdrive drive client_id="YOUR_CLIENT_ID" client_secret="YOUR_CLIENT_SECRET" scope="drive.file"

   # 2. Create the encrypted layer pointing to the single root folder gdrive:PC_Backup_Encrypted:
   rclone config create gdrive_crypt crypt remote="gdrive:PC_Backup_Encrypted" filename_encryption="standard" directory_name_encryption="true" password="YOUR_MASTER_PASSWORD" --obscure
   ```
   *(Note: If port `53682` is busy when `rclone config create gdrive` opens the browser, run `taskkill /F /IM rclone.exe` first and re-run the command.)*

3. **End-to-End Encryption Verification Test (Optional):**
   To verify that filenames and contents are encrypted inside `PC_Backup_Encrypted` and decrypted via `gdrive_crypt:`:
   ```powershell
   # Upload a small test file through the encrypted remote:
   "Hello from encrypted backup" | Out-File "$env:TEMP\rclone_crypt_test.txt" -Encoding utf8
   rclone copy "$env:TEMP\rclone_crypt_test.txt" gdrive_crypt:
   Remove-Item "$env:TEMP\rclone_crypt_test.txt"

   # 1. Check what Google Drive sees (encrypted filenames inside PC_Backup_Encrypted):
   rclone lsf gdrive:PC_Backup_Encrypted

   # 2. Check what you see through gdrive_crypt (decrypted filenames):
   rclone lsf gdrive_crypt:

   # 3. Clean up the test file:
   rclone deletefile gdrive_crypt:rclone_crypt_test.txt
   ```

---

### Step 4: Create or Update the Windows Task Scheduler Jobs

Both scheduled tasks invoke the same unified `backup.bat` script with explicit `<ORIGEN> <DESTINO>` arguments (replace `C:\path\to\backup` below with the actual folder where `backup.bat` is stored):

#### Task 1: `Local Hard Drive Backup` (Runs Daily at 11:30 PM as Administrator)
Open an **Administrator** PowerShell window (right-click PowerShell → *Run as administrator*) and run:
```powershell
$backupDir = "C:\path\to\backup"
$action = New-ScheduledTaskAction -Execute "$backupDir\backup.bat" -Argument "E:\ D:\" -WorkingDirectory $backupDir
$trigger = New-ScheduledTaskTrigger -Daily -At "23:30"
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName "Local Hard Drive Backup" -Action $action -Trigger $trigger -Settings $settings -RunLevel Highest -Description "Nightly Robocopy mirror from E:\ to D:\" -Force
```
*(If the task already exists and you only want to update its arguments from an Administrator PowerShell window, run:)*
```powershell
$backupDir = "C:\path\to\backup"
$action = New-ScheduledTaskAction -Execute "$backupDir\backup.bat" -Argument "E:\ D:\" -WorkingDirectory $backupDir
Set-ScheduledTask -TaskName "Local Hard Drive Backup" -Action $action
```

#### Task 2: `Cloud Encrypted Backup` (Runs Daily at 12:00 AM)
Open PowerShell and run:
```powershell
$backupDir = "C:\path\to\backup"
$action = New-ScheduledTaskAction -Execute "$backupDir\backup.bat" -Argument "E:\ gdrive_crypt:Current" -WorkingDirectory $backupDir
$trigger = New-ScheduledTaskTrigger -Daily -At "00:00"
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 72)
Register-ScheduledTask -TaskName "Cloud Encrypted Backup" -Action $action -Trigger $trigger -Settings $settings -Description "Daily encrypted backup of E:\ to Google Drive (gdrive_crypt:Current inside PC_Backup_Encrypted) with Archive versioning" -Force
```

---

## 6. Troubleshooting & Maintenance Quick Reference

* **Where are `Current` and `Archive` located on my Google Drive?**  
  Both live **inside the single root folder `PC_Backup_Encrypted`** (`gdrive:PC_Backup_Encrypted`). Nothing is ever placed outside `PC_Backup_Encrypted` in the root of your Google Drive. Because folder names inside `PC_Backup_Encrypted` are encrypted, `Current` and `Archive` appear as encrypted folder names on the Google Drive web interface, and as `Current/` and `Archive/` when accessed through `gdrive_crypt:`.
* **Why do filenames look like gibberish (`uk83nsblls...`) on the Google Drive website?**  
  That is normal. `directory_name_encryption = true` encrypts folder and file names before uploading so Google cannot index or scan your private files. Always view or restore files via `cloud_inventory.txt`, `rclone` CLI, or `browse_cloud_backup.bat`.
* **What happens if I hit Google Drive's 750 GB/day upload limit during a large initial backup?**  
  `backup.bat` (in Cloud Mode) includes `--drive-stop-on-upload-limit`. Once 750 GB is uploaded in a 24-hour window, `rclone` stops cleanly, updates `cloud_inventory.txt` & `.csv` with everything uploaded so far, and resumes automatically on the next night's run.
* **What if `E:\` or `D:\` is unplugged when the scheduled task runs?**  
  `backup.bat` checks for `<ORIGEN>\.source_drive` (and `<DESTINO>\.backup_target` for local backup) before doing anything. If a drive is missing or letters swap, the script aborts immediately with exit code `1` so no files are deleted.
* **Where are the log and inventory files?**  
  Everything lives together inside the same directory as `backup.bat` (`C:\path\to\backup\`):
  * Local Mirror Log (`backup.bat E:\ D:\`): `BackupLog.txt`
  * Cloud Backup Log (`backup.bat E:\ gdrive_crypt:Current`): `BackupCloudLog.txt`
  * Cloud Inventories: `cloud_inventory.txt` and `cloud_inventory.csv`
