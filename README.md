# LedgR Flutter (`ledgr_flutter`)

Multi-ledger accounting & offline-first ERP built with **Flutter (`3.50.3`) + SQLite (`sqflite` / `sqflite_common_ffi`)** for **Android `.apk` (Phase 1, Mobile-First)** and **Windows `.exe` (Phase 2)**.

## Architecture Highlights
- **Mobile-First 4-Tab Navigation (`< 768px`):** Fixed edge-to-edge safe bottom bar (`Hub | Ledger | + Entry | More`) with native Android `WindowCompat.setDecorFitsSystemWindows(window, false)`, `adjustResize` IME handling, and theme-matched `SystemUiOverlayStyle`.
- **Desktop Workspace (`>= 768px`):** Persistent Left Navigation Rail, multi-column Statement / Trial Balance / Day Book tables, inline `QuickVoucherBar`, and keyboard shortcuts (`Alt+H`, `Alt+L`, `Alt+N`, `Ctrl+E`).
- **0-ms Optimistic Saves + 8-Second 1-Tap `UNDO`:** SQLite transactions (`ledgers`, `accounts`, `vouchers`, `users`, `audit_logs`, `app_settings`, `sync_tombstones`, `sync_queue`, `undo_snapshots`) update the UI immediately and sync sequentially in the background.
- **Wire-Compatible Cloud Bridge Sync:** Matches `LedgR_Cloud_Bridge` (`PBKDF2-HMAC-SHA256` 100k + `AES-256-GCM`), Drive Central Vault recovery, 120-day tombstones, deterministic 2-pass voucher reconciliation, and `LEDGR-SYNC-V1:` QR pairing with `ledgr_desktop`.
- **Accounting & Exports:** 5 currencies (`THB`, `USD`, `EUR`, `SGD`, `JPY`), 7 account groups, SAP FB08 reversals, `periodLockDate`, Master Excel (`.xlsx`), Executive PDF (A4 landscape), CSV, and `ledgr-data.json` import/export.

## Local Build Commands (`D:` Drive Tooling)

```powershell
# Phase 1: Android Release APK (runs analyze, test, and flutter build apk --release)
.\tool\build_android.ps1

# Phase 2: Windows Release EXE (runs analyze, test, and flutter build windows --release)
.\tool\build_windows.ps1
```
