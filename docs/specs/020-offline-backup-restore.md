# 020 — Offline Backup & Restore

| Item | Value |
|---|---|
| Date | 2026-12-09 |
| Status | Done (code, `flutter analyze` clean, backup format checked locally with Dart); build and tests via CI |
| Requirement | FR-09a, NFR-05 |
| Feedback | F-27 |
| Design | Canvas: App screens rows "Backup" (Home reminder, Settings, Back up, Backing up, Home after reinstall, Restore, Merge or replace); Dark theme: reminder, Settings, Merge or replace |

## Goal
After uninstalling and installing moments again, a restore brings back every moment, tag, photo, video, diary page, custom sticker, voice note and PIN — without internet and without an account.

## Scope
**Included:** Settings screen; encrypted backup file saved where the user chooses; restore from Settings or from the empty Home; Merge / Replace; Home reminder; Android Auto Backup off.
**Not included:** Google Drive / Telegram upload (postponed; they can reuse this file format), automatic scheduled backups, incremental backups.

## Functionality
- **Home:** a ⚙ Settings button next to the grid/list toggle. Reminder banner "No backup in N days" / "No backup yet" with **Later** (hides it for 7 days) and **Back up**, when the last backup — or, without one, the first moment — is older than 14 days.
- **Empty Home** (nothing on the phone): "Have a backup?" card with **Restore from backup**.
- **Settings:** Backup (last backup date and size, **Back up now**, **Restore from backup**, explanation), Reminder (on/off), About (Credits, Version).
- **Back up:** "24 moments · 1,204 items · about 1.2 GB"; password + repeat (at least 8 characters, must match); warning that a forgotten password cannot be recovered; **Choose where to save** opens the Android file picker with the name `moments-backup-<yyyy-mm-dd>.moments`.
- **Backing up… / Restoring…:** progress bar, "652 of 1,204 items", "650 MB of 1.2 GB", Cancel (asks first; nothing is saved or changed). Back is blocked while it runs. A cancelled or failed backup deletes the unfinished file.
- **Restore:** pick a file → file card (name, date made, counts, size) without the password; "Choose another file"; password; free-space check ("Needs 1.2 GB · 18.4 GB free on this phone", Restore disabled when there is not enough). Wrong password → "Wrong password." under the field. A backup from a newer app version → "Update the app first".
- **Merge or replace** (only when the phone has data): **Merge** (default) — moments with the same name + date are joined (media appended, diary pages stacked, the phone's PIN wins), files with identical content are kept once, everything else is added; **Replace** (red) — everything on the phone is deleted first.
- Done → back to Home, "Restored 24 moments and 1,204 items".

## Technical design
| Item | Detail |
|---|---|
| File format (`lib/data/backup/backup_format.dart`) | `MOMENTSB` + u32 header length + header JSON (plain: format, created_at, app_version, schema, counts, bytes, KDF and cipher parameters — counts only, no names) + chunks (`u32 length, u8 last, ciphertext + 16-byte tag`). Plaintext = entries `u16 name length, name, u64 size, bytes`, ended by a zero name length |
| Encryption | AES-256-GCM per 1 MiB chunk; nonce = 4-byte random prefix + 8-byte chunk index; AAD = header bytes + index + last flag (detects changed, reordered, truncated or extended files). Key = PBKDF2-HMAC-SHA256, 300,000 iterations, 16-byte random salt. Packages `cryptography` + `cryptography_flutter` (native AES on Android) |
| Entries | `moments.db` (snapshot), `media/<id>`, `stickers/<id>`, `voice/<id>`. Only these names are accepted on restore (no path traversal) |
| Files (`lib/data/backup/backup_io.dart`, `MainActivity.kt`) | Platform channel `moments/backup_documents`: Storage Access Framework create/open document, streamed write/read in chunks on a background thread, delete unfinished document, free space. No temporary copy of the backup |
| Backup (`backup_service.dart`) | Database snapshot (checkpoint + copy) → header → database → every file referenced by `media`, `stickers`, `voice_notes`; settings `backup.last_at`, `backup.last_bytes` |
| Restore | 1) Decrypt every entry into `<app data>/restore_tmp` (the whole file is authenticated before anything changes). 2) `MomentsRepository.importBackup` in one transaction: Replace deletes all rows; stickers, tags, moments (match name_key + moment_date), media (duplicates by size + SHA-256), media tags, voice notes, diary pages (`remapNotesJson`: new ids for `mediaId`, `voiceId`, `c:<sticker id>`), covers, missing settings. 3) After commit: move staged files into `media/` / `stickers/`, delete the old files (Replace), remove the staging folder |
| Reminder | Settings `backup.reminder` (`off`), `backup.snooze_until`; `BackupService.reminderFor` (tested) |
| Android | `android:allowBackup="false"` — Auto Backup stops at 25 MB and could restore the database without its photos |
| New files | `lib/data/backup/*`, `lib/features/backup/backup_screens.dart`, `backup_widgets.dart`, `lib/features/settings/settings_screen.dart`, `lib/core/app_info.dart` (version shown in Settings and written into backups) |
| Tests | `test/backup_test.dart`: round trip, header without password, no plain content, wrong then right password, truncated / changed / extended file, other files refused, entry size check, safe entry names, reminder rule, id remapping, byte/count formatting |

## Decisions & rationale
| Decision | Rationale |
|---|---|
| Own file format instead of ZIP | Streams GBs with constant memory and authenticated encryption in one pass; no extra archive package |
| Header readable without password | The Restore screen shows date, counts and size before the password, and checks free space |
| Password always required | The backup contains photos of locked moments; without encryption anyone holding the file could see them |
| Restore = import (Replace = wipe + import) | One code path for a fresh install, Merge and Replace; ids are remapped instead of copying the database file |
| Check the whole file before changing anything | A damaged or wrong file can never leave the phone half restored |
| Storage Access Framework via a small platform channel | The user chooses any location; no storage permission; no temporary copy of a large file |

## How to verify
1. Settings → Back up now → password twice → Choose where to save → Download → progress → "Backup saved · …". The file is in Download.
2. Uninstall moments, install again → empty Home shows "Have a backup?" → Restore from backup → pick the file → wrong password → "Wrong password." → right password → Restore → Home shows all moments; open a diary page: photos, stickers, voice notes are there; a locked moment still asks for its PIN.
3. With data on the phone: restore → dialog → Merge → no duplicates of identical photos; restore the same file again → nothing doubles. Replace → only the backup's data remains.
4. Cancel during backup → no file left; cancel during restore → nothing changed.
5. Change one setting date or wait: with the last backup older than 14 days the Home banner appears; Later hides it.
6. Dark mode: Settings, banner and dialog follow the Dim theme.

## Fix history
| Date | Problem | Fix |
|---|---|---|
| — | — | — |
