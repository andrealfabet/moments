# Tech Stack — moments

| Item | Value |
|---|---|
| Last updated | 2026-12-09 |
| Related documents | [REQUIREMENTS.md](../REQUIREMENTS.md), [docs/specs/](specs/) |

This document describes the technologies used, the reasons for them, and the project's technical rules. Whenever there is a new dependency or tool, this document is updated.

---

## 1. Summary

| Layer | Choice |
|---|---|
| Framework | **Flutter 3.50.2** (stable channel) |
| Language | **Dart 3.14.2** |
| Platform | **Android** (first release), **iOS** (prepared, to follow) |
| UI kit | `material_ui` (Material 3, split out of the SDK since Flutter 3.47) with a custom theme |
| Local database | **SQLite** via `sqflite` (plain SQL, no code generation) |
| File storage | Photos/videos: **references** to the phone's gallery (MediaStore), no copies (spec 022, planned); app private directory (`path_provider`) for voice notes, stickers and legacy files |
| State management | Flutter's built-in `ChangeNotifier` / `ValueNotifier` + `ListenableBuilder` — no extra library |
| Navigation | Built-in `Navigator` (imperative, `MaterialPageRoute`) |
| Font | Space Grotesk (headings, bundled, variable 134 KB) + system font (Roboto) for body text |
| App icon | **Full vector** adaptive icon (VectorDrawable), no PNG |

**Selection principles:** lightweight (NFR-11 to 14), offline-first, as few dependencies as possible, no analytics/ads/tracking SDKs.

---

## 2. Development Environment

| Tool | Version / Location |
|---|---|
| Flutter SDK | 3.50.2 in `%USERPROFILE%\dev\flutter` (on the user PATH) |
| Dart | 3.14.2 (bundled with Flutter) |
| Java (JDK) | 21 LTS (Gradle uses JVM target 17) |
| Android SDK | `%LOCALAPPDATA%\Android\Sdk` (env `ANDROID_HOME`), platform android-36.1, build-tools 37.0.0 |
| Gradle | Project's own wrapper (Kotlin DSL, `build.gradle.kts`) |
| Dev OS | Windows 11 |

### Setup from scratch
```bash
git clone <repo> moments && cd moments
flutter pub get
flutter run            # to a connected Android phone/emulator
```

### Daily commands
| Purpose | Command |
|---|---|
| Static analysis | `flutter analyze` |
| Unit/widget tests | `flutter test` |
| Build debug APK | `flutter build apk --debug` |
| Release build (Play Store) | `flutter build appbundle --release` |
| Check size | `flutter build apk --release --analyze-size --target-platform android-arm64` |

---

## 3. Dependencies

### 3.1 In use now
| Package | Version | Function | Why chosen |
|---|---|---|---|
| `material_ui` | ^1.1.0 (lock 1.13.0) | Material 3 components | Official Flutter package |
| `image_picker` | ^1.2.4 | Take photos/videos with the phone's camera app | Official plugin; camera app via `ACTION_IMAGE_CAPTURE` / `ACTION_VIDEO_CAPTURE` (spec 018) → no camera permission needed. Gallery picking moves to the in-app picker over the local gallery index (spec 022, planned; until then the system Photo Picker is used) |
| `sqflite` | ^2.4.6 | SQLite database | Lightweight, mature, no build_runner |
| `path_provider` | ^2.1.6 | App documents directory location | Official plugin |
| `path` | ^1.9.1 | File path utilities | Official Dart package |
| `video_player` | ^2.14.1 | Play videos in the viewer | Official plugin; only initialized when a video is opened |
| `intl` | ^0.20.3 | Date formatting, English locale | Official Dart package |
| `record` | ^7.2.0 | Record voice notes (AAC `.m4a`) | Native MediaRecorder, lightweight; playback uses the existing `video_player` |
| `gal` | ^3.0.1 | Save page exports to the gallery | MediaStore; no permission on Android 11+ |
| `crypto` | ^3.0.8 | SHA-256 for the moment PIN hash (spec 015) and duplicate detection on restore (spec 020) | Official Dart package, tiny |
| `cryptography` | ^2.9.0 | Backup encryption: AES-256-GCM, PBKDF2-HMAC-SHA256 (spec 020) | Maintained, audited API; pure Dart fallback |
| `cryptography_flutter` | ^2.3.4 | Native (Android) AES for large backups | Same API, much faster than pure Dart |
| `flutter_svg` | ^2.5.1 | Renders OpenMoji SVG stickers | Pure Dart, vector rendering, works offline |
| `share_plus` | ^13.3.1 | Share page exports via the share sheet | The most common Flutter community plugin |

Dev: `flutter_test`, `flutter_lints` ^6.0.0, `sqflite_common_ffi` ^2.4.7 (SQLite on the test machine, spec 021).

Gallery access (spec 022, planned): **no new package** — own platform channel `moments/gallery` in `MainActivity.kt` (section 6). `photo_manager` was considered and rejected for size (it adds Glide and more than needed).

### 3.2 Planned (next phases)
| Package (candidate) | For | Requirement |
|---|---|---|
| `file_picker` | File attachments other than photos/videos (PDF, documents) | FR-01 |
| Storage Access Framework folder (own channel) | Documents (PDF etc.) by reference from a chosen folder — later phase of spec 022 | FR-01 |
| ML Kit Image Labeling (on-device) | Auto-tag suggestions for gallery photos — later phase of spec 022 | FR-02 |
| `perfect_freehand` | Smooth freehand doodles | FR-11.2 |
| `flutter_quill` / `appflowy_editor` | Rich text inside page text boxes | FR-11.2 |
| ML Kit Subject Segmentation / TFLite | Automatic cutout stickers | FR-11.4 |
| `google_sign_in` + `googleapis` (Drive) | Backup & restore | FR-09 |
| `flutter_secure_storage` | Store backup tokens | NFR-03 |

Every new package must be evaluated for its impact on APK size before it is added.

---

## 4. Architecture

```
lib/
├── main.dart              # entry point
├── app.dart               # MaterialApp + theme
├── theme.dart             # colors, typography (light & dark)
├── core/                  # pure utilities (no Flutter UI): tag normalization, date formatting
├── data/                  # database, models, repository, file storage
├── features/              # screens per feature (home, capture, moment, tag, media)
└── widgets/               # reusable UI components (logo, thumbnail)
```

### 4.1 Layers
| Layer | Responsibility | Rules |
|---|---|---|
| `core/` | Pure logic, easy to unit test | Does not import Flutter UI |
| `data/` | SQLite, media files, models | A single `MomentsRepository` as the data access gateway; the UI does not write SQL |
| `features/` | Screens & interaction | Reads data through the repository; refreshes via `repository.revision` (`ValueNotifier<int>`) |
| `widgets/` | Visual components | Stateless where possible |

### 4.2 Data flow
1. The UI calls a repository method (e.g. `commitDraft`).
2. The repository runs a SQLite transaction + file operations.
3. The repository increments `revision` → listening screens reload their data.

---

## 5. Data Storage

### 5.1 Files
```
<app documents>/
├── moments.db            # SQLite database
├── stickers/             # self-made sticker PNGs (cutout)
└── media/                # voice notes + legacy `file` items (unique timestamp-based names)
```
- **Photos and videos are no longer stored in `media/`** (spec 022, planned): moments keeps only a reference to the phone's gallery (MediaStore `_ID` in `assets.store_id`).
  - Camera files (returned by the phone's camera app into the app cache) are inserted into the gallery at `DCIM/Camera`, then the cache file is deleted; the draft stores the asset. A shot returned after Android stopped the app is recovered on the next start (`retrieveLostData`).
  - Gallery picks (Capture › Gallery, moment "Add media") reference the existing gallery item — nothing is copied.
  - Old app copies in `media/` are **moved once** into the gallery album `Pictures/moments` on upgrade (resumable job, the app file is deleted after the move is verified).
  - moments never deletes a gallery file: removing an item, deleting a moment or the PIN-lockout deletion removes only moments data and links.
- `media/` keeps voice notes and legacy items of type `file` (app-owned, `assets.source = 'app'`).
- `restore_tmp/` exists only during a restore (decrypted backup, removed afterwards). Backup files themselves live wherever the user saved them (spec 020).

### 5.2 Database schema (v1)
| Table | Key columns | Notes |
|---|---|---|
| `moments` | id, name, name_key, moment_date (yyyy-MM-dd), notes (diary page JSON, see spec 005), cover_media_id, created_at, updated_at | `UNIQUE(name_key, moment_date)`; `name_key` = lowercased + trimmed name |
| `media` | id, moment_id (NULL while a draft), type (photo/video/file), path, original_name, captured_at, created_at, is_draft, sort_order | Indexes on `moment_id`, `is_draft` |
| `tags` | id, name (UNIQUE) | Name already normalized (`a-z0-9-`) |
| `media_tags` | media_id, tag_id | Composite PK, `ON DELETE CASCADE` |
| `stickers` (v2) | id, path, created_at | Self-made stickers (PNG in `stickers/`), spec 006 |
| `voice_notes` (v3) | id, moment_id, path, duration_ms, waveform (JSON), created_at | Diary page voice recordings (`.m4a` in `media/`), spec 007 |
| `settings` (v4) | key, value | Small preferences: `home.moment_layout` (spec 009), `diary.recent_colors` (JSON list, spec 012), `diary.recent_stickers` (JSON list, spec 013), `backup.last_at`, `backup.last_bytes`, `backup.reminder`, `backup.snooze_until` (spec 020) |
| `moments.notes_text` (v5) | plain text of the diary page | Kept in sync with `notes`; used by search, spec 010 |
| `moments` (v6) | `note_color`, `pin_hash`, `pin_salt`, `lock_fails`, `lock_first_fail_at`, `lock_level`, `lock_until` | Note color (spec 014), PIN lock & lockout (spec 015) |
| `moments` (v7) | `is_unsorted` (0/1) | The Unsorted moment (spec 021): name `Unsorted`, `name_key` `''`, `moment_date` `0001-01-01`; at most one |
| `media.moment_id` | `NULL` only while a draft | Since v7, items of a deleted moment move into Unsorted; the v6 → v7 upgrade moves old "No moment" items there (spec 021) |
| `assets` (v8, spec 022, planned) | id, source (`gallery`/`app`), store_id (MediaStore `_ID`, UNIQUE, NULL for app files), type (photo/video/file), mime, display_name, album (`BUCKET_DISPLAY_NAME`), relative_path, taken_at (ms; `DATE_TAKEN`, fallback `DATE_ADDED`), date_modified, size, path (only `source='app'`), fingerprint (NULL; `size:taken_at:sha256(first 64 KB)`, computed lazily for tagged / moment assets), missing_since (NULL), created_at | Local index of every photo/video moments can see in the gallery + app-owned legacy files + missing items still used by a moment. Indexes on `store_id` (unique), `taken_at`, `album`, `missing_since` |
| `asset_tags` (v8, spec 022, planned) | asset_id, tag_id | Composite PK, both `ON DELETE CASCADE`, index on `tag_id`. Tags belong to the asset (same tags everywhere); a tag with no `asset_tags` rows is deleted |
| `media` (v8, spec 022, planned) | id, asset_id (NOT NULL → `assets(id)` `ON DELETE CASCADE`), moment_id (NULL while a draft), is_draft, sort_order, created_at | Rebuilt as a **moment item** (keeps its ids: diary elements store `mediaId`, `moments.cover_media_id` points at it); `UNIQUE(moment_id, asset_id)` — one photo can be in several moments. `type`/`path`/`original_name`/`captured_at` move to `assets` |
| `media_tags` (v8, spec 022, planned) | — | Replaced by `asset_tags` (merged per asset in the v7 → v8 upgrade) |
| `moments.is_unsorted` (v8, spec 022) | — | Unused, always 0: the v7 → v8 upgrade dissolves the Unsorted moment (its item links are removed; assets and tags stay). The column is kept because Android 8 ships SQLite older than 3.35 (no `DROP COLUMN`) |
| `settings` (v8, spec 022, planned) | new keys | `gallery.group` (days/months/tags/albums), `gallery.order` (newest/oldest), `gallery.recent_searches` (JSON list, max 8), `gallery.last_generation`, `gallery.last_sync_at`, `gallery.migrated` (0/1, plus progress) |

Why a full index of the gallery (not only tagged items): search by year/month/album and the "Untagged" count must be one indexed SQLite query (< 100 ms on 50,000 items); metadata only, no pixels (≈ a few MB for 50k rows).

Foreign keys enabled (`PRAGMA foreign_keys = ON`). Schema changes use `onUpgrade` with a version number.

---

## 6. Android

| Setting | Value | Reason |
|---|---|---|
| `applicationId` | `com.momentsdiary.moments` | Temporary; change before the Play Store release |
| `minSdk` | **26** (Android 8.0) | Full vector adaptive icon without PNG; reaches >95% of active devices |
| `targetSdk` / `compileSdk` | Flutter default | Follows the latest SDK |
| Release | `isMinifyEnabled = true`, `isShrinkResources = true` | Small APK size (NFR-11) |
| Auto Backup | `android:allowBackup="false"` — the app has its own backup file (spec 020) | Android's 25 MB limit could restore the database without its photos |
| Platform channel | `moments/backup_documents` in `MainActivity.kt` — Storage Access Framework create/open + streamed read/write (spec 020) | No storage permission, no temporary copies |
| Platform channel (spec 022, planned) | `moments/gallery` in `MainActivity.kt` — methods `permissionState`, `requestPermission`, `scan(sinceGeneration)` (paged rows), `allIds()`, `generation()`, `thumbnail(id, px)` (JPEG via `ContentResolver.loadThumbnail` on API 29+, `MediaStore.*.Thumbnails` below), `readBytes(id)`, `contentUri(id)` (for `video_player`), `saveToGallery(path, type, relativePath)` → store_id, `moveIntoGallery(path, …)` (migration); `observe` = **EventChannel** fed by a `ContentObserver` on Images + Video | Gallery index by reference without a new package; sync = full scan on first grant, then incremental (`MediaStore.getGeneration` on API 30+, `DATE_MODIFIED` on 26–29) + deletions by comparing `allIds()` on start, resume and observer events (debounced 1 s); trashed items count as deleted |
| Signing | One release key (RSA 4096, alias `moments`) from GitHub Secrets / `android/key.properties`; debug key only as fallback (spec 019) | Updates install over the old app and keep the data |
| Distribution | App Bundle (`.aab`) → split per ABI automatically by the Play Store | Small download |

### 6.1 Permissions
| Permission | Source | When requested |
|---|---|---|
| `CAMERA` | **Not declared** — the phone's camera app takes photos/videos (spec 018) | — |
| `RECORD_AUDIO` | `record` plugin | When recording a voice note |
| `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` (API 33+); `READ_MEDIA_VISUAL_USER_SELECTED` (API 34+, partial access); `READ_EXTERNAL_STORAGE` (maxSdk 32) | app manifest, for the `moments/gallery` channel (spec 022, planned) | From the Gallery tab "Allow access" (and Capture › Gallery). Without it, Moments and capture keep working (own inserted/migrated items stay readable on Android 10+); the Gallery tab shows the access screen. With partial access the Gallery tab shows only the allowed items |
| `WRITE_EXTERNAL_STORAGE` (maxSdk 29) | app manifest, for `gal` and (spec 022, planned) gallery inserts | Saving exports on Android 8–10; camera shots / migrated copies inserted into the gallery on Android 8–9 (no permission needed for own inserts on Android 10+) |
| `INTERNET` | **Not in the release build** | Added later only for backup (FR-09) |

### 6.2 Icon & splash
- `mipmap-anydpi/ic_launcher.xml` → adaptive icon: ink-colored background, vector foreground, monochrome (themed icon Android 13+).
- Android 8–11 splash: `launch_background.xml`; Android 12+: `values-v31/styles.xml` (SplashScreen API).

---

## 7. iOS (prepared, not yet worked on)
- The `ios/` folder already exists from the scaffold.
- Not yet: AppIcon 1024 (default/dark/tinted), permission texts in `Info.plist` (`NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSPhotoLibraryUsageDescription`), iOS OAuth client for backup.

---

## 8. Design & Theme
| Token | Light | Dark ("Dim", spec 011) |
|---|---|---|
| Background | `#FAFAF8` | `#1C1B19` |
| Surface (card, sheet) | `#FFFFFF` | `#262522` |
| Raised surface | `#FFFFFF` | `#302E2B` |
| Primary text (ink) | `#141414` | `#F0EDE7` |
| Secondary text | `#6B6862` | `#ABA69D` |
| Line | `#E7E5E0` | `#3A3835` |
| Accent (record red) | `#FF4D2E` | `#FF4D2E` |
| Diary paper | `#FCFBF8` | `#FCFBF8` (paper stays light) |
| Desk around paper | `#EEECE7` | `#1C1B19` |
| Sticky notes | `#FFF1B8` `#FFE1E6` `#DCE8FF` `#DDF3E4` | `#EFE3A6` `#EFD2D8` `#CDDAF0` `#CDE3D4`, ink text |

Stickers in the picker always sit on paper tiles (`#FCFBF8`). All tokens live in `lib/theme.dart`; the design system boards on the canvas show the same values.

Typography: Space Grotesk for headings (display/headline/title), system font for body text. No gradients, glassmorphism, or emoji as icons (see REQUIREMENTS section 8).

---

## 9. Performance (budget)
| Metric | Target | How |
|---|---|---|
| Play Store download | < 25 MB | Minify + shrink, App Bundle, minimal dependencies |
| Cold start | < 2 seconds | No heavy initialization in `main()`; DB opened lazily |
| Memory while browsing | < 200 MB | `Image.file(cacheWidth: …)` — decode at display size |
| Scroll | 60 fps | `ListView.builder` / `GridView.builder` (lazy) |
| Video | — | Video thumbnails are placeholders; the player is only created when opened |
| Gallery index & search (spec 022, planned) | < 100 ms on 50,000 assets | One indexed SQLite query (`assets.taken_at`, `assets.album`, `asset_tags.tag_id`); metadata only, no pixels |
| Gallery thumbnails (spec 022, planned) | Decode at display size | `ContentResolver.loadThumbnail` at the tile's pixel size (API 29+), lazy grid |
| Gallery sync (spec 022, planned) | No background process | Incremental (MediaStore generation on API 30+, `date_modified` on 26–29) on app start, resume and observer events only; full scan once after the first permission grant |

---

## 10. Quality & Conventions
- **Lint:** `flutter_lints` (analysis_options.yaml).
- **Tests:** unit tests for `core/` (e.g. tag normalization) and repository logic.
- **Language:** code & identifiers in English; UI text in English.
- **Git:** one commit per task, commit messages describe only the changes, not pushed by the agent; `.env.local` is never committed.
- **Tech spec:** every task has a document at `docs/specs/NNN-task-name.md`.

---

## 11. Environment Constraints (known)
- **Endpoint security (Symantec/Broadcom) blocks the Flutter engine executables** in `%USERPROFILE%\dev\flutter\bin\cache\artifacts\engine\windows-x64\` (`impellerc.exe`, `gen_snapshot.exe`, `font-subset.exe`, `flutter_tester.exe`) → `flutter build` and `flutter test` fail with "Access is denied". `flutter analyze` still works.
- Solution:
  - **Now:** builds, tests, and APKs are produced on GitHub Actions (`.github/workflows/android.yml`, spec [003](specs/003-ci-android-build.md)).
  - **Permanent:** ask IT to add the Flutter SDK folder to the endpoint security allowlist so builds & `flutter run` can work locally.

---

## 12. Bundled assets
| Folder | Content | Size | License |
|---|---|---|---|
| `assets/fonts/` | Space Grotesk variable font | 134 KB | SIL OFL 1.1 |
| `assets/openmoji/` | 4,495 OpenMoji color SVGs + `index.json` (spec 013) | 14 MB raw, ~4.7 MB in the APK | CC BY-SA 4.0 (credit in the app) |

Regenerate OpenMoji with `python -I tool/openmoji_import.py <openmoji.json> <svg-color-dir> <version>`.

## 13. Shaders
| File | Use | Notes |
|---|---|---|
| `shaders/black_hole.frag` | Black-hole delete animation (spec 017) | Compiled by `impellerc` during the build — only in CI, since the local machine blocks it; a non-shader fallback runs if it cannot load |
