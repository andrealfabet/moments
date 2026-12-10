# 022 — Gallery References and Tagging

| Item | Value |
|---|---|
| Date | 2026-12-09 |
| Status | Done — all 6 phases (code, `flutter analyze` clean); tests and build via CI after merge of PR #2 |
| Requirement | FR-01, FR-02, FR-05, FR-06, FR-07, FR-08, FR-09a, FR-12 |
| Feedback | F-29 |
| Supersedes | Spec 021 (Unsorted moment) |
| Design | Canvas: App screens, section "Proposal F-29 — Gallery: find any photo by tag" (Gallery allow access, Gallery Days, Gallery › Tags, Sort and group sheet, Search start / typing / results, Long-press select, Tag many at once, Photo viewer, Tag detail, Capture › Gallery picker, Capture, Moment detail with missing items, Missing item sheet, Remove items, Delete moment, Lock note, Settings › Backup, Restore finished, One-time move); Dark theme: the "Proposal — Dark: …" boards |

## Goal
moments stops copying photos and videos into its own folder and keeps only a **reference** to the item in the phone's gallery. With that, moments becomes a better gallery: every photo and video on the phone can be tagged and found again by tag, moment, album, month or year. **Search is the flagship feature** and must stay simple: one field where each word narrows the result.

When a photo is deleted from the phone's gallery, moments notices it, takes it out of its tags at once, shows it as **Missing** in its moments, and deletes a tag that no other item uses.

## Scope
**Included:**
- Schema v8: a local index of the phone's gallery (`assets`), tags on the asset, a moment item that points at an asset (one photo can be in several moments).
- Android platform channel `moments/gallery`: permission, full and incremental sync, thumbnails, reading, saving into the gallery, change events.
- Deletion handling: Missing items, tag clean-up, one snackbar per sync.
- Home with two tabs **Moments · Gallery**; the Tags tab is removed (tags live in Gallery › group by Tags).
- Gallery tab: allow-access screen, Days / Months / Tags / Albums, Newest / Oldest, long-press select, bulk tagging, Add to moment, photo viewer panel, Tag detail with a "Gallery" group.
- Gallery search: start screen, typed tokens, suggestions, results, "Narrow down", recent searches.
- Capture: camera shots saved into `DCIM/Camera`; the Gallery button opens an in-app picker.
- One-time move of existing app copies into the album `Pictures/moments`.
- Backup format v2 (data + links only) and restore re-match; v1 files still restore.
- Unsorted (spec 021) removed and dissolved on upgrade.
- New texts: delete moment, remove items, lock note, Settings › Backup, restore result.

**Not included:**
- Documents (PDF etc. through a SAF folder) — later phase.
- On-device auto-tag suggestions (ML Kit) — later phase.
- Deleting gallery files from inside moments (never, by design).
- iOS.

## Functionality

### Home
- Two tabs: **Moments · Gallery**. The old **Tags** tab is gone.
- The header search icon (spec 010: moments + diary text) is shown on the **Moments** tab only. On the Gallery tab the big search field replaces it.

### Gallery tab — allow access (no permission yet)
- Home header and tabs (Gallery active), a tag icon, the title **"Tag your whole gallery"** and the text "Your phone's gallery sorts photos only by date and album. Let moments see them and you can add your own tags."
- Three points:
  - "Tag any photo or video — one at a time or many at once."
  - "Find them again by tag, not only by date or album."
  - "Nothing is copied: photos stay in your gallery, moments keeps only the tags."
- Note: "If you allow only some photos, the Gallery tab shows only those."
- Button **Allow access** → Android permission dialog. When granted, the first full scan starts and the tab shows its progress.
- Without the permission, Moments and Capture keep working; the Gallery tab keeps showing this screen.

### Gallery tab — Days (default view)
- Search field "Search tags, moments, dates" (52 px pill).
- Below it: segmented **Days · Tags · Albums** and a sort button **"Newest"**.
- 4-column edge-to-edge grid grouped by day ("Today", "Sat, 7 Dec 2026"). The day header shows the moment name(s) of that day on the right, or the item count when there is no moment.
- A tagged tile shows a small dark pill (tag icon + number of tags) at the bottom-left; a video shows a play icon at the bottom-right.
- Tap → photo viewer. Long-press → select mode.

### Sort and group sheet (sort button)
- **Group by:** Days · Months · Tags ("Each tag as an album, Untagged first") · Albums ("Folders on the phone, e.g. Camera, WhatsApp").
- **Order:** Newest first · Oldest first.
- The choice is remembered (settings `gallery.group`, `gallery.order`).

### Gallery › group by Tags
- First a dashed card: **"Untagged — 1,204 items without a tag"** with the button **Tag now**, which opens the untagged items.
- Then a 2-column grid of tag "albums": a 2 × 2 mosaic of the latest 4 items, the tag name and the count. Tap a tag → Tag detail.

### Long-press select
- Header "4 selected" + **Select day**; checkmarks on selected tiles.
- Bottom bar: **Tag** (filled) and **Add to moment** (outline). There is no delete: moments never deletes gallery files.

### Tag many at once (sheet "Tag 4 items")
- Field "Add a tag…" with the usual normalization (`a-z0-9-`) and autocomplete.
- "On these items": a tag on all selected items is a filled chip with ✓; a tag on some is a dashed chip "family 2 of 4".
- "Recent" tags with a +.
- Tap a tag → put it on all selected items. Tap a filled tag → take it off all. **Done** closes the sheet.

### Photo viewer
- Black viewer with the date and time as title.
- Bottom paper panel:
  - **Tags**: chips with × and a dashed **Add tag** chip.
  - **In moments**: the unlocked moments that contain this photo (tap opens the moment). A locked moment shows only "In a locked moment".
  - **Add to moment**.
  - Footer: "IMG_20261212_164210.jpg · DCIM/Camera · 3.1 MB".

### Tag detail (from Gallery › Tags)
- Title = tag name; subtitle "52 items · 2 moments".
- One group per unlocked moment, then a last group **Gallery** (image icon) "Not in a moment · 40 items".

### Gallery search
- **Start:** back + focused field; **Recent** (last searches with their counts); **Your tags** (chips with counts); **Shortcuts**: Untagged, Videos, This month.
- **Typing:** words that are already recognized become dark tokens with an icon (tag / date / moment / album) and ×. The word being typed shows suggestions grouped as Dates (years, months), Moments, Tags, Albums, each with its item count, ranked by count. Helper text: "Each word narrows the results: it can be a tag, a moment, an album, a month or a year."
- **Results:** tokens (e.g. "beach" + "2026"); "31 items" + sort "Newest"; **Narrow down**: dashed chips such as "+ family 12", "+ sunset 8", "+ Bali Trip 6" — the tags and moments that occur most in the current result; tap adds a token. Results are grouped by month, with moment names.
- Words combine with AND; each word matches by prefix, case-insensitive.

### Capture
- The screen shows the line "Shots are saved in your phone's gallery (DCIM/Camera)."
- **Photo / Video** still open the phone's camera app (spec 018). The shot is saved into the phone's gallery (`DCIM/Camera`) and added to the draft.
- **Gallery** opens the in-app picker: the same grid, album switch "Recent ▾", numbered selection, **Add (3)**. It needs the gallery permission and asks for it when missing.
- The Tag step still needs at least one tag and the Moment step a moment. The rule "every media item must have a tag" now applies to moment items only; other gallery photos may be untagged.
- Discarding a draft removes only the draft links; photos already taken stay in the phone's gallery.

### Moment detail — missing items
- Subtitle "12 Dec 2026 · 8 items · 2 missing".
- A missing tile has a soft background, a dashed border, a crossed-image icon and "Missing".
- After a sync that found deletions, a snackbar: "2 photos were deleted from your gallery. Tag "sunset" was removed — no other item used it." **OK**.
- The cover falls back to the first item that is not missing.
- Tap a missing tile → **Missing item sheet**: "Photo not found", the file name + "Taken 12 Dec 2026, 16:42"; "It was deleted from your phone's gallery and is no longer in any tag." "Restored it from the gallery's trash? It comes back here by itself, without its tags." Buttons **Remove from moment** / **Keep as missing**.
- A photo moved to the gallery's trash counts as deleted. When it is restored from the trash it comes back in its moments by itself, without its tags.

### Remove items from a moment
- Multi-select in a moment → dialog "Remove 3 items from this moment?" — "They stay in Gallery with their tags, and in your phone's gallery." — "Only this moment changes." Buttons **Cancel** / **Remove**.

### Delete a moment
- Dialog: "\"Concert night\" and its diary page will be deleted. Its 4 photos stay in Gallery with their tags, and in your phone's gallery."
- The moment, its diary page and its voice notes are deleted. Its photos keep their tags and stay in Gallery and in the phone's gallery. There is no Unsorted moment any more.
- The automatic deletion after too many wrong PINs (spec 015) does the same: it removes the moment and its links; the photos stay.

### Lock (set PIN)
- Note on the set-PIN screen: "The PIN hides this moment inside moments only. Its photos and videos stay visible in your phone's gallery."
- A locked moment's items still appear in the Gallery tab, but its name, notes and diary text never appear in Gallery search, suggestions, Tag detail groups or the viewer ("In a locked moment").

### Settings › Backup and restore
- "Last backup 9 Dec 2026, 21:40 · 3.8 MB".
- Text: "One small encrypted file with all moments, tags, diary pages and voice notes, plus a link to each photo and video. The photos and videos stay in your phone's gallery — keep them safe with your gallery's cloud backup. Save the file outside moments, e.g. in Download or a cloud drive app."
- **Restore finished:** "14 moments · 37 tags · 6 diary pages"; card "Found in your gallery 212 of 220" with a bar; "8 photos and videos are not on this phone. They show as missing in their moments — restore them to your gallery from your cloud backup and moments finds them on the next start." **Done**.

### One-time move (first start after the upgrade)
- Screen "Moving photos to your gallery": "moments now keeps your photos and videos in the phone's gallery instead of its own folder. This happens once."
- Progress "120 of 340 · Album: Pictures/moments" + bar.
- "Each photo is moved, not copied, so storage use does not grow. If moments closes, it continues next time — nothing is lost."

## Technical design

### Schema v8
| Table | Detail |
|---|---|
| `assets` (new) | Local index of every photo/video moments can see in MediaStore, plus app-owned legacy files, plus missing items still used by a moment. Columns: `id` PK, `source` (`gallery` \| `app`), `store_id` INTEGER UNIQUE NULL (MediaStore `_ID`), `type` (photo / video / file), `mime`, `display_name`, `album` (`BUCKET_DISPLAY_NAME`), `relative_path`, `taken_at` (ms; `DATE_TAKEN`, fallback `DATE_ADDED`), `date_modified`, `size`, `path` (only for `source = 'app'`), `fingerprint` NULL, `missing_since` NULL, `created_at`. Indexes: `store_id` (unique), `taken_at`, `album`, `missing_since` |
| `asset_tags` (new) | `(asset_id, tag_id)` PK, both `ON DELETE CASCADE`, index on `tag_id`. Replaces `media_tags`: tags belong to the asset |
| `media` (rebuilt) | Now means **moment item**. Keeps its ids (diary page elements store `mediaId`, `moments.cover_media_id` points at it). Columns: `id`, `asset_id` NOT NULL REFERENCES `assets(id)` ON DELETE CASCADE, `moment_id` (NULL while draft), `is_draft`, `sort_order`, `created_at`; `UNIQUE(moment_id, asset_id)`. `type`, `path`, `original_name`, `captured_at` move to `assets` |
| `tags` | Unchanged. A tag with no `asset_tags` rows is deleted |
| `moments` | `is_unsorted` kept but unused (always 0) |
| `media_tags` | Dropped after its rows are moved |
| Settings keys | `gallery.group` (days \| months \| tags \| albums), `gallery.order` (newest \| oldest), `gallery.recent_searches` (JSON list, max 8), `gallery.last_generation`, `gallery.last_sync_at`, `gallery.migrated` (0/1, plus progress) |

`fingerprint` is reserved and not filled in v1: matching by MediaStore id, file name, size and date taken proved enough, and hashing would need reading every file. The full index (not only tagged items) is needed so that search by year / month / album and the "Untagged" count are one indexed SQLite query (< 100 ms on 50,000 items). It holds metadata only, no pixels (a few MB for 50,000 rows).

### Migration v7 → v8
**Database part (`onUpgrade`, one transaction):**
1. Create `assets` and `asset_tags`.
2. For every old `media` row: one `assets` row with `source = 'app'`, `type`, `path`, `display_name` (= `original_name` or file name), `taken_at` (= `captured_at`), `size` (file size).
3. Copy `media_tags` into `asset_tags`, merged per asset.
4. Rebuild `media` with `asset_id`, keeping ids, `moment_id`, `is_draft`, `sort_order`, `created_at`; drop `media_tags`.
5. Dissolve Unsorted: delete the `media` rows of the Unsorted moment (their assets and tags stay), delete the Unsorted moment (`is_unsorted` stays as an unused column).

**File part (resumable job at app start, "Moving photos to your gallery" screen):** for each asset with `source = 'app'` and type photo / video: insert into MediaStore under `Pictures/moments`, stream-copy the file, verify the size, set `store_id` / `source = 'gallery'` / `relative_path` / `album`, clear `path`, then delete the app file. Crash-safe per item; progress is kept in `gallery.migrated`. Works without the read permission (own inserts). Items of type `file` stay `source = 'app'` in `media/`.

### Platform channel `moments/gallery`
In `MainActivity.kt`, same pattern as `moments/backup_documents` (work on a background thread). No new Flutter package: `photo_manager` was considered but brings Glide and more than needed.

| Method | Detail |
|---|---|
| `permissionState` / `requestPermission` | none / partial / full |
| `scan(sinceGeneration)` | Paged rows (id, type, mime, display name, album, relative path, taken, modified, size) of Images + Video |
| `allIds()` | `LongArray` of all visible `_ID`s, for deletion detection |
| `generation()` | `MediaStore.getGeneration` (API 30+) |
| `thumbnail(id, px)` | JPEG bytes via `ContentResolver.loadThumbnail` (API 29+), `MediaStore.*.Thumbnails` below |
| `readBytes(id)` | For the viewer, diary page and export |
| `contentUri(id)` | For `video_player` (`VideoPlayerController.contentUri`) |
| `saveToGallery(path, type, relativePath)` | Inserts a file into MediaStore, returns `store_id` (camera shots, v1 restore) |
| `moveIntoGallery(path, …)` | Migration insert + copy + verify |
| `observe` | EventChannel; a `ContentObserver` on Images + Video sends change events |

### Gallery sync
- **When:** a full scan on the first permission grant (paged, isolate-friendly, progress on the Gallery tab); then incremental on app start, on resume and on observer events (debounced 1 s). Android cannot notify a closed app, so changes made while moments is closed are found at the next start or resume.
- **Incremental:**
  1. New and changed rows since `gallery.last_generation` (API 30+) or since `gallery.last_sync_at` by `DATE_MODIFIED` (API 26–29) → upsert by `store_id`.
  2. A `store_id` that belongs to a missing asset (restored from trash) → clear `missing_since`. Its tags are not restored.
  3. Deletions: `allIds()` compared with `assets.store_id` (`source = 'gallery'`, not yet missing). Trashed items (`IS_TRASHED`, API 30+) count as deleted.
  4. Store `gallery.last_generation` and `gallery.last_sync_at`.
- **On deletion of an asset:** delete its `asset_tags`; delete tags left without rows; if a non-draft `media` row uses it, keep the asset with `missing_since = now`; otherwise delete the asset row. Draft items that use it are dropped.
- **Result:** one event per sync with the counts and the removed tag names → the snackbar.
- Missing assets that came from a restore (no `store_id` on this phone) are re-matched on each sync (see Backup).

### Search (Gallery)
- Split the query on spaces. Each token is matched against: tag names (prefix), names of unlocked moments (word prefix), album names (prefix), English month names and short names ("dec", "december"), and 4-digit years. A token may match several kinds (OR within the token); the result is the assets that match **all** tokens.
- Recognized tokens become typed chips (tag / date / moment / album).
- Suggestions for the word being typed: up to 3 per kind, ranked by item count.
- "Narrow down": the top 6 tags / moments that co-occur in the current result and are not yet in the query, with counts.
- Recent searches: `gallery.recent_searches`, max 8.
- Locked moments (`pin_hash` set) are never matched, suggested or shown by name.
- All local SQLite; target < 100 ms on 50,000 assets (indexes on `taken_at`, `album`, `asset_tags.tag_id`). Input escaped as in spec 010 (`escapeLike`, SQL parameters).

### Capture
- Camera: `image_picker` camera source unchanged. The returned cache file is inserted into `DCIM/Camera` with `saveToGallery`, the cache file is deleted, and the draft stores the asset. Own inserts need no permission on Android 10+; Android 8–9 use the existing `WRITE_EXTERNAL_STORAGE` (maxSdk 29). `recoverLostCaptures()` (spec 018) does the same for recovered shots.
- Gallery pick (Capture and moment **Add media**): in-app picker over `assets` instead of the system Photo Picker, which returns only temporary copies without gallery ids.

### Backup format v2
- Entries: database snapshot, voice notes, custom stickers, legacy `file` items. No photos or videos.
- Restore imports assets as links and re-matches each one in the phone's gallery: first the same MediaStore id with the same `display_name + size`, else `display_name + size + taken_at`, else `display_name + size`. Not found → Missing, keeping its tags and moment links; every later sync links missing restored items whose name + size show up in the gallery. The result screen shows "Found in your gallery X of Y".
- Format v1 files (with media) still restore: their photos and videos are written into `Pictures/moments` as gallery items.

### Permissions (`AndroidManifest.xml`)
- Add `READ_MEDIA_IMAGES`, `READ_MEDIA_VIDEO` (API 33+), `READ_MEDIA_VISUAL_USER_SELECTED` (API 34+, partial access), `READ_EXTERNAL_STORAGE` with `maxSdkVersion="32"`.
- `WRITE_EXTERNAL_STORAGE` maxSdk 29 is already declared (inserts on Android 8–9).
- Still no `INTERNET`, no `CAMERA`.

### Files to change
| File | Change |
|---|---|
| `lib/data/database.dart` | Schema v8, `_createV8(migrate:)`; remove `unsortedMomentId`, `dropEmptyUnsorted`, `adoptKeptItems` |
| `lib/data/models.dart` | New `Asset` (incl. missing state); `MediaItem` points at an asset; types for gallery groups, search tokens, sync result; `Moment` drops the Unsorted flag |
| `lib/data/repository.dart` | Tags on assets (`setMediaTags` → asset tags, bulk add/remove); drafts and `commitDraft` on assets; `deleteMomentToUnsorted` removed, `deleteMoment` removes links only (also for PIN lockout); `deleteMedia(Items)` → remove from moment; `mediaByTag` adds the Gallery group; `tagSummaries` from `asset_tags`; gallery queries, search, sync apply, migration job; `importBackup` for v2 + re-match |
| New `lib/data/gallery/` | Channel wrapper, sync, search, one-time move (file names to be chosen in phase 1–2) |
| `lib/data/backup/backup_format.dart`, `backup_service.dart`, `backup_io.dart` | Format v2 entries, no media; v1 restore into `Pictures/moments`; restore counts |
| `lib/features/home/home_screen.dart` | Tabs Moments · Gallery; `_TagGrid` and the Tags tab removed; search icon on Moments only |
| New `lib/features/gallery/` | Gallery tab, allow access, sort sheet, select mode, bulk tag sheet, search screen, picker, move screen |
| `lib/features/capture/capture_screen.dart`, `capture_flow.dart` | Save shots to `DCIM/Camera`; in-app picker; new line of text |
| `lib/features/media/media_viewer_screen.dart`, `media_tags_sheet.dart` | Viewer panel (tags, In moments, Add to moment, footer); asset tags; video via `contentUri` |
| `lib/features/tag/tag_detail_screen.dart` | Subtitle with moments count; Gallery group |
| `lib/features/moment/moment_detail_screen.dart`, `delete_moment.dart` | Missing tiles, subtitle, missing sheet, remove dialog, new delete dialog; Unsorted UI removed |
| `lib/features/lock/pin_screen.dart` (set-PIN) | Lock note |
| `lib/features/search/search_screen.dart` | Moments-tab search unchanged; tag counts come from `asset_tags`; no Unsorted filter |
| `lib/features/settings/settings_screen.dart`, `lib/features/backup/backup_screens.dart` | New backup text; restore result screen |
| `lib/widgets/media_thumb.dart`, `media_grid.dart`, `lib/features/diary/page_elements.dart` | Thumbnails / bytes via the channel; missing tile |
| `lib/features/home/note_colors.dart` | Unsorted colors removed |
| `android/app/src/main/kotlin/com/momentsdiary/moments/MainActivity.kt` | Channel `moments/gallery` + EventChannel |
| `android/app/src/main/AndroidManifest.xml` | Read permissions above |
| Tests | `test/unsorted_test.dart` replaced by migration, asset/tag, sync and search tests (`sqflite_common_ffi`); `test/backup_test.dart` for v2 and v1 |

## Changes to earlier specs
| Spec | Change |
|---|---|
| 021 Unsorted | Superseded by this spec; Unsorted dissolved on upgrade |
| 014 / 016 delete items | "Delete" becomes "Remove from moment" (references only) |
| 015 PIN lock | The lockout auto-delete removes the moment and its links; photos stay in the gallery |
| 018 Capture | Camera output saved into `DCIM/Camera`; Gallery button opens the in-app picker |
| 020 Backup | Backup format v2 (no media); re-match on restore |
| 010 Search | Unchanged for the Moments tab; Gallery search is new |
| 002 Group by Tag | The Tags tab is replaced by Gallery › Tags + Tag detail |

## Decisions & rationale
| Decision | Why | Source |
|---|---|---|
| Removing inside moments never deletes the gallery file (remove from moment, delete moment, PIN-lockout) | moments only references; the gallery owns the files | Owner |
| Existing app copies are moved once into `Pictures/moments`, the app copy deleted after verify | Storage does not grow | Owner |
| Backup = data + links + tags; photos re-matched on restore | Photos are protected by the gallery's own cloud backup; the file stays small | Owner |
| PIN hides the moment inside moments only, said on the lock screen | The photos are in the phone's gallery anyway | Owner |
| Gallery is a Home tab; Home = Moments · Gallery; Tags tab removed | Tags live in Gallery › group by Tags | Owner |
| Tags belong to the photo, not to the moment item | Same tags everywhere; a photo can be in several moments without duplication | Owner |
| v1 = photos + videos only | Documents and auto-tag suggestions are later phases | Owner |
| Unsorted removed | Photos of a deleted moment stay in Gallery with their tags | Owner |
| Camera shots → `DCIM/Camera`; migrated copies → `Pictures/moments` (photos and videos together) | Like the phone's own camera | Default (not asked) |
| Trash counts as deleted; restore from trash returns the item without its tags | Tags are removed at deletion time | Default (not asked) |
| Search words combine with AND, prefix, case-insensitive; tag filter chips (OR) dropped | One way to search, each word narrows | Default (not asked) |
| Home header search icon only on the Moments tab | The Gallery tab has its own search field | Default (not asked) |
| Legacy `file` items stay app-owned in `media/` | No gallery for them in v1 | Default (not asked) |
| Locked moments' items visible in Gallery, but never their name, notes or diary text | They are visible in the phone's gallery anyway; the moment stays private | Default (not asked) |
| Remove-items dialog text | Makes clear nothing leaves the gallery | Default (not asked) |
| Capture still needs ≥ 1 tag and a moment; gallery photos may be untagged | Keeps the capture rule; untagged gallery photos are normal | Default (not asked) |
| Discarding a draft removes only the links | Shots are already in the phone's gallery | Default (not asked) |
| Own platform channel instead of `photo_manager` | Lightweight; same pattern as `moments/backup_documents`; no Glide | Technical |
| Full metadata index of the gallery | Search by year / month / album and "Untagged" as one indexed query | Technical |
| Keep `media` ids (moment item) | Diary page elements and covers point at them | Technical |
| In-app picker instead of the system Photo Picker | The Photo Picker returns temporary copies, not gallery ids | Technical |

## Implementation phases
Each phase is one commit. Per phase: `dart format`, `flutter analyze` locally; tests and APK in CI.
1. Schema v8 + repository on assets (tags on assets, multi-moment items) + migration of the database rows; Unsorted dissolved; tests. **Done 2026-12-09.** Notes: the old `media` ids become the asset ids, so `media/<id>` backup entries stay valid; `importBackup` reads v7 and v8 backup databases; deleting a moment and removing items now keep the photos (dialogs and the PIN-lockout notice say so); Tag detail shows a last group "Gallery — Not in a moment" (items in no moment or only in locked moments; their item id is the negative asset id, and the viewer hides moment actions for them). Until phase 3, app-owned photos that leave every moment stay in the app folder and are visible only through Tag detail.
2. Platform channel `moments/gallery` + permission + full / incremental sync + deletion handling (missing items, tag clean-up, snackbar). **Done 2026-12-09.** Notes: `lib/data/gallery/gallery_channel.dart` (interface + Android implementation), `lib/data/gallery/gallery_sync.dart` (serialized sync, started once at app start, again on resume and on debounced gallery change events), `GalleryChannel.kt`. Upserts use UPDATE + INSERT OR IGNORE because Android 8–10 ship SQLite < 3.24 (no `ON CONFLICT … DO UPDATE`). There is no permission screen until phase 4: to try phase 2 on a phone, grant "Photos and videos" in Android Settings › Apps › moments. Android 10+ accepts photos only under `DCIM/` or `Pictures/` and videos only under `DCIM/` or `Movies/`, so the one-time move (phase 3) puts photos into `Pictures/moments` and videos into `Movies/moments` — both show as the album "moments". On Android 13 with only one of photos/videos allowed, access counts as partial (no deletion handling). On Android 8–9 the permission request also asks for storage write access, needed to add files to the gallery.
3. Capture to `DCIM/Camera` + in-app picker + one-time file move to `Pictures/moments`. **Done 2026-12-09.** Notes: `lib/data/gallery/media_source.dart` gives one way to show or read a photo whether it is an app file or a gallery item (`GalleryImage` loads thumbnails / full photos through the channel; videos play from their `content://` uri). `captureToGallery` keeps the shot as an app file if the gallery refuses it (e.g. Android 8–9 without storage access). The move puts videos into `Movies/moments` (see phase 2 notes), runs one item at a time (copy → size check → link → delete the app file) and returns `false` on the first failure, to retry at the next start. Until phase 6, a backup file contains only the photos still in the app folder — the pull request is merged only after phase 6.
4. Home Gallery tab: Days / Months / Tags / Albums, sort, select, bulk tag sheet, viewer panel, Tag detail Gallery group; Tags tab removed. **Done 2026-12-09.** Notes: code in `lib/features/gallery/` (tab, access, feed, grid screen for an album / Untagged, sort sheet, selection, tag-many and add-to-moment sheets); the viewer's bottom panel (tags, In moments, Add to moment, file info) works for gallery items and moment items alike and can be collapsed. The tag-many sheet saves each tap at once (Done only closes it). Texts added without a board: "Allow access to photos in your phone's settings." (permission denied for good), empty states ("No photos or videos here yet.", "No tags yet.", "Every photo and video has a tag."), "Could not add. Please try again.". A changed gallery access (e.g. more photos allowed) triggers a full scan. The video play badge stays centred on tiles, as in the moment grids.
5. Gallery search (start, suggestions, results, narrow down, recent). **Done 2026-12-09.** Notes: `lib/features/gallery/gallery_search.dart` + `gallery_search_widgets.dart`; the data side (`searchAssets`, `searchCount`, `searchSuggestions`, `narrowDown`, `recentSearches`) is in the repository. A word becomes a chip when it is tapped as a suggestion, or on space / the keyboard's search key when exactly one suggestion fits or one matches exactly; backspace on empty text removes the last chip. A chip matches only its own kind (tag, moment, album, month, year): a word that fits several kinds offers each kind as its own suggestion, instead of one chip that matches any of them. Typing 3+ letters of "untagged" / "videos" also offers those shortcuts. Recent searches ignore the order of the words. Suggestions only offer moments, tags and albums that have photos.
6. Backup v2 + restore re-match + result screen; texts (Settings, lock, remove items, delete moment). **Done 2026-12-10.** Notes: the backup writer did not change — the file simply holds the database (with the gallery links) and the app's own files. Restore asks for gallery access right before it starts, syncs the gallery, links each backed-up photo (see Backup) and shows "Restore finished" with "Found in your gallery X of Y". Replace keeps the gallery index; tags of the backup that no restored item uses are dropped. A v1 backup's photos come back as app files and move into the gallery at the next start, reusing a gallery copy with the same name + size instead of saving a second one. Texts added without a board: the singular missing line ("1 photo or video is not on this phone…"), the Restore subtitle "Moments, tags, diary pages, stickers, voice notes, PINs and the links to your photos and videos come back.", Home "Bring back your moments, tags and photo links from a backup file."

## How to verify
**Phase 1**
1. Install the v7 build, create moments with tagged photos, an Unsorted moment and a draft. Update to the new build.
2. All moments, tags, covers and diary pages are unchanged; the draft is still there.
3. Unsorted is gone from Home; its photos are still listed under their tags.
4. Delete a moment: its tags remain. Run the new tests (CI).

**Phase 2**
1. Grant access: the first scan shows progress, then every photo/video of the phone is indexed.
2. Take a photo with the phone's camera app (outside moments), return to moments: it appears without a restart.
3. Delete a tagged photo that is in a moment from the phone's gallery: on return, the snackbar names the removed tag; the moment shows "1 missing"; the tag disappears if nothing else used it; the cover falls back.
4. Restore it from the gallery's trash: it returns in its moment, without its tags.
5. Delete a photo while moments is closed: detected at the next start.

**Phase 3**
1. Capture → Photo → shot: the photo is in the phone's gallery under `DCIM/Camera` and in the draft; the Capture line is shown.
2. Capture → Gallery: the in-app picker with "Recent ▾", numbered selection, **Add (3)**.
3. Discard a draft: the photos stay in the phone's gallery.
4. First start after the upgrade: "Moving photos to your gallery"; close the app midway, reopen → it continues; at the end the photos are in `Pictures/moments`, the app's `media/` holds only `file` items, storage use did not grow.

**Phase 4**
1. Home shows Moments · Gallery; no Tags tab; the search icon only on Moments.
2. Gallery Days grid, day headers with moment names, tag pills and play icons.
3. Sort sheet: Months / Tags / Albums and Oldest first; reopen the app → choice kept.
4. Gallery › Tags: Untagged card + **Tag now**; tag albums open Tag detail with the Gallery group last.
5. Long-press 4 items → Tag → add a tag, take one off, check "2 of 4" chips → Done.
6. Viewer: add/remove tags, "In moments", Add to moment, footer; a locked moment shows "In a locked moment".

**Phase 5**
1. Search start: Recent, Your tags, Shortcuts (Untagged, Videos, This month).
2. Type "beach 2026": tokens appear, results narrow with each word, grouped by month.
3. Suggestions while typing are grouped by kind with counts; "Narrow down" adds a token.
4. A locked moment's name never appears in suggestions or results.
5. With a large gallery (ideally 50,000 items) results feel instant.

**Phase 6**
1. Settings › Backup shows the new text; back up → the file is small (no photos).
2. Uninstall, reinstall, grant access, restore: "Found in your gallery X of Y"; not-found items show as missing; after restoring them from the cloud backup they are found on the next start.
3. Restore a v1 backup: its photos land in `Pictures/moments`.
4. Lock note, Remove-items dialog and Delete-moment dialog show the new texts. Dark mode: all new screens follow the Dim theme.

## Notes / follow-up work
Open points found while writing this spec, settled with defaults by Claude (2026-12-09; the owner may change them):
- **Partial access and revoked permission:** deletion handling runs only with full gallery access. With "selected photos only" or no access, items that are merely not visible keep their tags; only the app's own inserts (always visible on Android 10+) are checked.
- **Removing the last tag** of a photo is allowed everywhere (viewer, bulk sheet). The "at least one tag" rule applies to the capture flow only.
- **Add to moment** (Gallery selection, viewer): a sheet with the moment list and search, plus "New moment" (name + date, as in the Moment step). Photos keep their tags; no tag is required.
- **Tag detail and locked moments:** a locked moment's items with the tag appear in the **Gallery** group; the locked moment's name is never shown.
- **Months and Albums views:** Months = the Days grid with month headers ("December 2026"). Albums = 2-column album cards (2 × 2 mosaic, album name, count), like Gallery › Tags. The segmented control stays Days · Tags · Albums; Months is chosen in the Sort and group sheet (the segment then shows Days as active).
- **Search details:** month names need at least 3 letters ("dec"); a word that matches several kinds becomes one chip with the icon of the first kind in this order: tag, moment, album, date; no result: "Nothing matches these words" + "Remove a word to see more."
- **Fingerprints:** not used in v1 (see Schema v8); matching uses MediaStore id, name, size and date taken.
- **Merge restore of a v1 file:** before a v1 photo is written into `Pictures/moments`, the gallery index is checked for the same size + SHA-256 of the first 64 KB; a match is linked instead of inserted again.
- **Restore without permission:** the restore screen asks for gallery access first; without it the restore still runs, items show as Missing, and the re-match runs at the first full sync after access is granted.
- **`moments.is_unsorted`:** not dropped; the column stays and is always 0 from v8 on (no table rebuild with cascading foreign keys).
- **Legacy `file` items:** not shown in the Gallery tab (v1 is photos + videos); they stay in their moments, and their app file is deleted when no moment uses them any more (they have no gallery copy).
- **Diary page exports** (spec 008, `gal`, album `moments`) land in `Pictures/moments` and appear in the Gallery tab like any other photo — accepted.

Later phases: documents through a SAF folder; on-device auto-tag suggestions (ML Kit).

## Fix history
| Date | Problem | Fix |
|---|---|---|
| 2026-12-10 | CI after merging PR #3: `gallery_restore_test.dart` › match order failed with `UNIQUE constraint failed: assets.store_id` — the test's backup database held two items with the same MediaStore id (12), which a real backup cannot have | Test data fixed: the "NoName" item gets its own id (14). No app code changed |
